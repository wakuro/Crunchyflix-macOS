//
//  MPVClient.h
//  Crunchyflix
//
//  Objective-C bridge for libmpv C API
//  Thread-safe wrapper for mpv_handle lifecycle and commands
//
//  REQUIRES: libmpv.xcframework in project
//

#ifndef MPVClient_h
#define MPVClient_h

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Error domain for MPV errors
extern NSErrorDomain const MPVClientErrorDomain;

/// Error codes for MPVClient
typedef NS_ENUM(NSInteger, MPVClientErrorCode) {
  MPVClientErrorCodeCreateFailed = 1,
  MPVClientErrorCodeInitializeFailed = 2,
  MPVClientErrorCodeRenderContextFailed = 3,
  MPVClientErrorCodeCommandFailed = 4,
  MPVClientErrorCodePropertyFailed = 5
};

/// Objective-C wrapper for libmpv's mpv_handle
/// Provides thread-safe access to mpv functions
@interface MPVClient : NSObject

/// Whether the mpv instance is initialized and ready
@property(nonatomic, readonly) BOOL isInitialized;

/// Last error that occurred (if any)
@property(nonatomic, readonly, nullable) NSError *lastError;

#pragma mark - Lifecycle

/// Create and initialize a new mpv instance
/// @param error Error output if initialization fails
/// @return YES if successful, NO if failed
- (BOOL)initializeWithError:(NSError **)error;

/// Destroy the mpv instance and free resources
- (void)destroy;

#pragma mark - Options (must be set before initialize)

/// Set a string option
/// @param value Option value
/// @param name Option name
- (void)setOptionString:(NSString *)value forName:(NSString *)name;

/// Set an integer option
/// @param value Option value
/// @param name Option name
- (void)setOptionInt:(int64_t)value forName:(NSString *)name;

/// Set a double option
/// @param value Option value
/// @param name Option name
- (void)setOptionDouble:(double)value forName:(NSString *)name;

#pragma mark - Properties (can be set after initialize)

/// Set a string property
/// @param value Property value
/// @param name Property name
/// @return YES if successful
- (BOOL)setPropertyString:(NSString *)value forName:(NSString *)name;

/// Get a string property
/// @param name Property name
/// @return Property value or nil if not found
- (nullable NSString *)getPropertyString:(NSString *)name;

/// Set an integer property
/// @param value Property value
/// @param name Property name
/// @return YES if successful
- (BOOL)setPropertyInt:(int64_t)value forName:(NSString *)name;

/// Get an integer property
/// @param name Property name
/// @param defaultValue Default value if property not found
/// @return Property value
- (int64_t)getPropertyInt:(NSString *)name defaultValue:(int64_t)defaultValue;

/// Set a double property
/// @param value Property value
/// @param name Property name
/// @return YES if successful
- (BOOL)setPropertyDouble:(double)value forName:(NSString *)name;

/// Get a double property
/// @param name Property name
/// @param defaultValue Default value if property not found
/// @return Property value
- (double)getPropertyDouble:(NSString *)name defaultValue:(double)defaultValue;

/// Set a boolean property
/// @param value Property value
/// @param name Property name
/// @return YES if successful
- (BOOL)setPropertyBool:(BOOL)value forName:(NSString *)name;

/// Get a boolean property
/// @param name Property name
/// @param defaultValue Default value if property not found
/// @return Property value
- (BOOL)getPropertyBool:(NSString *)name defaultValue:(BOOL)defaultValue;

#pragma mark - Commands

/// Execute a command synchronously
/// @param command Command string (e.g., "loadfile /path/to/file")
/// @return YES if successful
- (BOOL)command:(NSString *)command;

/// Execute a command asynchronously
/// @param command Command string
/// @param replyUserdata Userdata for reply identification
- (void)commandAsync:(NSString *)command replyUserdata:(uint64_t)replyUserdata;

/// Execute a command with arguments array
/// @param args Array of command arguments
/// @return YES if successful
- (BOOL)commandWithArgs:(NSArray<NSString *> *)args;

#pragma mark - Events

/// Request observation of a property
/// @param name Property name to observe
/// @param replyUserdata Userdata for event identification
/// @param format Expected format (0 = string)
- (void)observeProperty:(NSString *)name
          replyUserdata:(uint64_t)replyUserdata
                 format:(int)format;

/// Stop observing a property
/// @param replyUserdata Userdata used when starting observation
- (void)unobserveProperty:(uint64_t)replyUserdata;

#pragma mark - Internal Access (for Render Context)

/// Get the raw mpv_handle pointer (for render context creation)
/// @warning Only use for render context setup
- (void *_Nullable)rawHandle;

@end

NS_ASSUME_NONNULL_END

#endif /* MPVClient_h */
