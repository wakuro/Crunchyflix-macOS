//
//  MPVMetalView.swift
//  Crunchyflix
//
//  Optimized NSOpenGLView for mpv video embedding using the Render API
//  Uses vo=libmpv with mpv_render_context for proper SwiftUI integration
//

import AppKit
import OpenGL.GL
import OpenGL.GL3
import SwiftUI

// Suppress OpenGL deprecation warnings
#if canImport(Darwin)
    import Darwin
#endif

// MARK: - MPV OpenGL View

/// NSOpenGLView that hosts mpv video output using the Render API
final class MPVOpenGLView: NSOpenGLView {

    // MARK: - Properties

    /// Reference to the MPV handle
    private var mpvHandle: OpaquePointer?

    /// MPV render context
    private var renderContext: OpaquePointer?

    /// Dedicated render queue — keeps GL flushBuffer() OFF the main thread
    private let renderQueue = DispatchQueue(
        label: "com.crunchyflix.mpv.render",
        qos: .userInteractive
    )

    /// Timer source on the render queue.
    ///
    /// Rangé dans une boîte non isolée pour que `deinit` — toujours
    /// `nonisolated`, alors que `NSView` est `@MainActor` — puisse l'arrêter
    /// sans franchir l'acteur (ARC-03).
    private let renderTimerBox = RenderTimerBox()
    private var renderTimer: DispatchSourceTimer? {
        get { renderTimerBox.timer }
        set { renderTimerBox.timer = newValue }
    }

    /// Flag for initialization
    private var isConfigured = false

    /// Flag for render updates — set from mpv callback thread, read from render thread
    private var needsRender: Bool = false

    /// Lock for thread-safe rendering
    private let renderLock = NSLock()

    /// Cached view dimensions — updated from main thread, read from render thread
    private var cachedWidth: Int32 = 0
    private var cachedHeight: Int32 = 0

    /// Current target frame rate - adapts to video FPS
    /// Default to 30fps, will be updated when video loads
    private var targetFrameRate: Double = 30.0

    /// Minimum frame rate (for safety)
    private let minFrameRate: Double = 24.0

    /// Maximum frame rate (caps at display refresh)
    private let maxFrameRate: Double = 60.0

    // MARK: - Initialization

    override init?(frame frameRect: NSRect, pixelFormat format: NSOpenGLPixelFormat?) {
        // Create pixel format suitable for mpv with HDR/Wide Color support
        let attrs: [NSOpenGLPixelFormatAttribute] = [
            UInt32(NSOpenGLPFAOpenGLProfile), UInt32(NSOpenGLProfileVersion3_2Core),
            UInt32(NSOpenGLPFAColorSize), 64,       // 16-bit per channel (RGBA float)
            UInt32(NSOpenGLPFAAlphaSize), 16,        // 16-bit alpha for float precision
            UInt32(NSOpenGLPFADepthSize), 24,
            UInt32(NSOpenGLPFADoubleBuffer),
            UInt32(NSOpenGLPFAAccelerated),
            UInt32(NSOpenGLPFANoRecovery),
            UInt32(NSOpenGLPFAColorFloat),           // Enable float pixel format for HDR
            0,
        ]

        guard let pixelFormat = NSOpenGLPixelFormat(attributes: attrs) else {
            Logger.error("[MPVOpenGLView] Failed to create pixel format")
            return nil
        }

        super.init(frame: frameRect, pixelFormat: pixelFormat)

        wantsBestResolutionOpenGLSurface = true
        wantsLayer = true
        layer?.isOpaque = true
        layer?.backgroundColor = CGColor.black

        // === EDR (Extended Dynamic Range) for HDR content ===
        // This tells macOS to allow pixel values > 1.0 on HDR-capable displays
        layer?.wantsExtendedDynamicRangeContent = true

        // Use RGBA16Float format for wide gamut / HDR rendering on the layer
        layer?.contentsFormat = .RGBA16Float

        Logger.debug("[MPVOpenGLView] Initialized with OpenGL 3.2 Core Profile (HDR/EDR enabled)")
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    deinit {
        // Le nettoyage complet (contexte GL, handle mpv) est fait explicitement
        // par `MPVPlayerWrapper.cleanup()`, sur le thread principal, avant la
        // destruction de mpv. Ici on se contente d'arrêter le timer : `deinit`
        // peut s'exécuter sur n'importe quel thread.
        renderTimerBox.cancel()
    }

    /// Clean up resources
    func cleanup() {
        stopRendering()
        destroyRenderContext()
        mpvHandle = nil
    }

    // MARK: - Frame Rate Management

    /// Update render timer to match video FPS
    /// Call this when video FPS is detected or changes
    func updateFrameRate(_ fps: Double) {
        // Clamp FPS to reasonable range
        let newFps = min(max(fps, minFrameRate), maxFrameRate)

        // Only update if significantly different (avoid micro-adjustments)
        guard abs(newFps - targetFrameRate) > 1.0 else { return }

        targetFrameRate = newFps
        Logger.debug("[MPVOpenGLView] Updating render timer to \(Int(newFps)) FPS (video native)")

        // If currently rendering, restart timer with new interval
        if renderTimer != nil {
            stopRendering()
            startRendering()
        }
    }

    // MARK: - Lifecycle Management

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()

        if window != nil {
            // View added to window - start rendering if configured
            if isConfigured {
                startRendering()
            }

            // Observe window notifications
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowDidChangeOcclusionState),
                name: NSWindow.didChangeOcclusionStateNotification, object: window)
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowDidMiniaturize),
                name: NSWindow.didMiniaturizeNotification, object: window)
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowDidDeminiaturize),
                name: NSWindow.didDeminiaturizeNotification, object: window)

            // Observe app lifecycle
            NotificationCenter.default.addObserver(
                self, selector: #selector(appDidResignActive),
                name: NSApplication.willResignActiveNotification, object: nil)
            NotificationCenter.default.addObserver(
                self, selector: #selector(appDidBecomeActive),
                name: NSApplication.didBecomeActiveNotification, object: nil)

        } else {
            // View removed from window - stop rendering
            stopRendering()
            NotificationCenter.default.removeObserver(self)
        }
    }

    @objc private func windowDidChangeOcclusionState(_ notification: Notification) {
        if window?.occlusionState.contains(.visible) == true {
            startRendering()
        } else {
            // Completely hidden (e.g. another workspace or minimized)
            stopRendering()
        }
    }

    @objc private func windowDidMiniaturize(_ notification: Notification) {
        stopRendering()
    }

    @objc private func windowDidDeminiaturize(_ notification: Notification) {
        startRendering()
    }

    @objc private func appDidResignActive(_ notification: Notification) {
        // Stop GL timer when app is not active. Audio continues via MPV.
        stopRendering()
    }

    @objc private func appDidBecomeActive(_ notification: Notification) {
        startRendering()
    }

    // MARK: - Dimension Caching

    /// Update cached dimensions from main thread (safe for NSView access)
    private func updateCachedDimensions() {
        let bounds = self.bounds
        let scale = window?.backingScaleFactor ?? 2.0
        cachedWidth = Int32(bounds.width * scale)
        cachedHeight = Int32(bounds.height * scale)
    }

    // MARK: - MPV Integration

    /// Configure the view with an mpv handle
    func configure(with mpv: OpaquePointer) {
        guard !isConfigured else { return }

        self.mpvHandle = mpv

        // Make context current on main thread for initial setup
        openGLContext?.makeCurrentContext()
        createRenderContext()

        // Cache initial dimensions
        updateCachedDimensions()

        // Clear the GL context from main thread — render thread will own it
        NSOpenGLContext.clearCurrentContext()

        isConfigured = true

        // Start rendering on dedicated queue
        startRendering()
    }

    private func createRenderContext() {
        guard let mpv = mpvHandle, let context = openGLContext else {
            Logger.error("[MPVOpenGLView] No mpv handle or GL context")
            return
        }

        context.makeCurrentContext()

        // Set up OpenGL get_proc_address callback
        let getProcAddress:
            @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) ->
                UnsafeMutableRawPointer? = { _, name in
                    guard let name = name else { return nil }
                    let symbolName = String(cString: name)
                    let RTLD_DEFAULT = UnsafeMutableRawPointer(bitPattern: -2)
                    return dlsym(RTLD_DEFAULT, symbolName)
                }

        // Create init params structure
        var initParams = mpv_opengl_init_params()
        initParams.get_proc_address = getProcAddress
        initParams.get_proc_address_ctx = nil

        // Build render params array
        var apiType = strdup(MPV_RENDER_API_TYPE_OPENGL)!
        defer { free(apiType) }

        var advancedControl: Int32 = 1

        var params: [mpv_render_param] = [
            mpv_render_param(
                type: MPV_RENDER_PARAM_API_TYPE, data: UnsafeMutableRawPointer(apiType)),
            mpv_render_param(
                type: MPV_RENDER_PARAM_OPENGL_INIT_PARAMS,
                data: UnsafeMutableRawPointer(&initParams)),
            mpv_render_param(
                type: MPV_RENDER_PARAM_ADVANCED_CONTROL,
                data: UnsafeMutableRawPointer(&advancedControl)),
            mpv_render_param(type: MPV_RENDER_PARAM_INVALID, data: nil),
        ]

        // Create the render context
        var ctx: OpaquePointer?
        let result = mpv_render_context_create(&ctx, mpv, &params)

        if result < 0 {
            let errorStr = String(cString: mpv_error_string(result))
            Logger.error("[MPVOpenGLView] Failed to create render context: \(errorStr)")
            return
        }

        self.renderContext = ctx
        Logger.debug("[MPVOpenGLView] OpenGL render context created")

        // Set update callback - only sets flag, doesn't trigger immediate render
        mpv_render_context_set_update_callback(
            ctx,
            { ctx in
                guard let ctx = ctx else { return }
                let view = Unmanaged<MPVOpenGLView>.fromOpaque(ctx).takeUnretainedValue()
                view.needsRender = true
            }, Unmanaged.passUnretained(self).toOpaque())
    }

    private func destroyRenderContext() {
        if let ctx = renderContext {
            mpv_render_context_free(ctx)
            renderContext = nil
        }
    }

    // MARK: - Rendering (Background Queue)

    private func startRendering() {
        guard renderTimer == nil else { return }
        guard renderContext != nil else { return }

        // Cache dimensions before starting render thread
        updateCachedDimensions()

        // Create a DispatchSourceTimer on the dedicated render queue
        let timer = DispatchSource.makeTimerSource(queue: renderQueue)
        let interval = 1.0 / targetFrameRate
        timer.schedule(
            deadline: .now(),
            repeating: interval,
            leeway: .milliseconds(1)
        )
        timer.setEventHandler { [weak self] in
            self?.renderFrameIfNeeded()
        }
        timer.resume()
        renderTimer = timer

        Logger.debug("[MPVOpenGLView] Render timer started at \(Int(targetFrameRate)) FPS (background queue)")
    }

    private func stopRendering() {
        renderTimer?.cancel()
        renderTimer = nil
    }

    /// Only render if needed — runs on dedicated renderQueue, never blocks main thread
    private func renderFrameIfNeeded() {
        guard let ctx = renderContext, let glContext = openGLContext else { return }

        // Quick check without lock
        guard needsRender else { return }

        // Acquire lock for render
        guard renderLock.try() else { return }
        defer { renderLock.unlock() }

        // Check again with lock
        let flags = mpv_render_context_update(ctx)
        let shouldRender = flags & UInt64(MPV_RENDER_UPDATE_FRAME.rawValue) != 0 || needsRender

        guard shouldRender else { return }
        needsRender = false

        // Make GL context current on this (render) thread
        glContext.makeCurrentContext()
        glContext.lock()
        defer { glContext.unlock() }

        // Use cached dimensions (updated from main thread)
        let width = cachedWidth
        let height = cachedHeight

        guard width > 0 && height > 0 else { return }

        // Set up FBO for default framebuffer with HDR support
        var fbo = mpv_opengl_fbo()
        fbo.fbo = 0
        fbo.w = width
        fbo.h = height
        fbo.internal_format = 0x881A  // GL_RGBA16F — 16-bit float for HDR rendering

        var flipY: Int32 = 1
        var blockForTarget: Int32 = 0  // Don't block - we handle timing ourselves

        var params: [mpv_render_param] = [
            mpv_render_param(
                type: MPV_RENDER_PARAM_OPENGL_FBO, data: UnsafeMutableRawPointer(&fbo)),
            mpv_render_param(type: MPV_RENDER_PARAM_FLIP_Y, data: UnsafeMutableRawPointer(&flipY)),
            mpv_render_param(
                type: MPV_RENDER_PARAM_BLOCK_FOR_TARGET_TIME,
                data: UnsafeMutableRawPointer(&blockForTarget)),
            mpv_render_param(type: MPV_RENDER_PARAM_INVALID, data: nil),
        ]

        // Render
        mpv_render_context_render(ctx, &params)

        // Swap buffers — this is the blocking call that previously caused hang risk
        // Now runs on renderQueue, NOT the main thread
        glContext.flushBuffer()

        // Report swap
        mpv_render_context_report_swap(ctx)
    }

    override func reshape() {
        super.reshape()
        // Update cached dimensions on main thread (reshape is always on main)
        updateCachedDimensions()
        needsRender = true
    }
}

// MARK: - SwiftUI Wrapper

/// SwiftUI wrapper for MPVOpenGLView
struct MPVOpenGLViewRepresentable: NSViewRepresentable {
    let mpvHandle: OpaquePointer?
    /// Weak reference to wrapper for FPS updates (optional)
    weak var wrapper: MPVPlayerWrapper? = nil

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: .zero)
        container.wantsLayer = true
        container.layer?.backgroundColor = CGColor.black

        if let glView = MPVOpenGLView(frame: .zero, pixelFormat: nil) {
            glView.autoresizingMask = [.width, .height]
            container.addSubview(glView)
            context.coordinator.glView = glView
        }

        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let mpv = mpvHandle, let glView = context.coordinator.glView,
            !context.coordinator.isConfigured
        {
            glView.configure(with: mpv)
            // Connect glView to wrapper for FPS-based timer updates
            wrapper?.glView = glView
            context.coordinator.isConfigured = true
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    class Coordinator {
        var glView: MPVOpenGLView?
        var isConfigured = false
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.glView?.cleanup()
    }
}

// Type aliases for compatibility
typealias MPVMetalView = NSView
typealias MPVMetalViewRepresentable = MPVOpenGLViewRepresentable

// MARK: - Preview

#Preview {
    MPVOpenGLViewRepresentable(mpvHandle: nil)
        .frame(width: 640, height: 360)
        .background(Color.black)
}

// MARK: - Render Timer Box

/// Conteneur non isolé pour le timer de rendu, accessible depuis `deinit`.
private final class RenderTimerBox: @unchecked Sendable {

    private let lock = NSLock()
    private var stored: DispatchSourceTimer?

    var timer: DispatchSourceTimer? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return stored
        }
        set {
            lock.lock()
            stored = newValue
            lock.unlock()
        }
    }

    func cancel() {
        lock.lock()
        let current = stored
        stored = nil
        lock.unlock()
        current?.cancel()
    }
}
