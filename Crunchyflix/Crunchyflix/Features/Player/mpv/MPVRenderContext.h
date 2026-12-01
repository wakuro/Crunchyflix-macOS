//
//  MPVRenderContext.h
//  Crunchyflix
//
//  Objective-C bridge for mpv Render API (mpv_render_context)
//  Manages GPU rendering with Metal/MoltenVK
//
//  REQUIRES: libmpv.xcframework with Vulkan/MoltenVK support
//

#ifndef MPVRenderContext_h
#define MPVRenderContext_h

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

NS_ASSUME_NONNULL_BEGIN

@class MPVClient;

/// Callback when mpv has a new frame to render
typedef void (^MPVRenderUpdateCallback)(void);

/// Objective-C wrapper for mpv Render API
/// Manages mpv_render_context for GPU-accelerated video output
@interface MPVRenderContext : NSObject

/// Whether the render context is initialized
@property(nonatomic, readonly) BOOL isInitialized;

/// Target Metal layer for rendering
@property(nonatomic, weak, nullable) CAMetalLayer *metalLayer;

/// Callback invoked when a new frame is ready
@property(nonatomic, copy, nullable) MPVRenderUpdateCallback updateCallback;

#pragma mark - Lifecycle

/// Create render context from MPV client
/// @param client The initialized MPVClient
/// @param error Error output if creation fails
/// @return YES if successful
- (BOOL)createWithClient:(MPVClient *)client error:(NSError **)error;

/// Destroy the render context
- (void)destroy;

#pragma mark - Rendering

/// Check if a new frame needs to be rendered
/// @return YES if mpv_render_context_update() returned MPV_RENDER_UPDATE_FRAME
- (BOOL)needsRender;

/// Render the current frame to the Metal layer
/// Call this from CVDisplayLink callback when needsRender is YES
/// @param drawable The Metal drawable to render to
/// @param renderPassDescriptor Render pass for the drawable
/// @return YES if rendering was successful
- (BOOL)renderToDrawable:(id<CAMetalDrawable>)drawable
    renderPassDescriptor:(MTLRenderPassDescriptor *)renderPassDescriptor;

/// Report that a frame was swapped (for timing)
- (void)reportSwap;

#pragma mark - Frame Info

/// Get the current video frame size
/// @param width Output width
/// @param height Output height
- (void)getVideoSize:(int *)width height:(int *)height;

@end

NS_ASSUME_NONNULL_END

#endif /* MPVRenderContext_h */
