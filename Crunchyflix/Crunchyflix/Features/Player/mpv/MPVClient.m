//
//  MPVClient.m
//  Crunchyflix
//
//  Objective-C implementation for libmpv C API bridge
//  Thread-safe wrapper with mandatory macOS Silicon options
//
//  REQUIRES: libmpv.xcframework in project
//

#import "MPVClient.h"

// Uncomment when libmpv.xcframework is added:
// #import <libmpv/client.h>

NSErrorDomain const MPVClientErrorDomain = @"com.crunchyflix.MPVClient";

@interface MPVClient () {
  // mpv_handle *_mpv;  // Uncomment when framework added
  void *_mpv; // Placeholder
  NSLock *_lock;
}
@end

@implementation MPVClient

#pragma mark - Lifecycle

- (instancetype)init {
  self = [super init];
  if (self) {
    _lock = [[NSLock alloc] init];
    _mpv = NULL;
    _isInitialized = NO;
  }
  return self;
}

- (void)dealloc {
  [self destroy];
}

- (BOOL)initializeWithError:(NSError **)error {
  [_lock lock];
  @try {
    if (_isInitialized) {
      return YES;
    }

    // TODO: Implement when libmpv.xcframework is available
    /*
    _mpv = mpv_create();
    if (!_mpv) {
        if (error) {
            *error = [NSError errorWithDomain:MPVClientErrorDomain
                                        code:MPVClientErrorCodeCreateFailed
                                    userInfo:@{NSLocalizedDescriptionKey:
    @"mpv_create() failed"}];
        }
        return NO;
    }

    // Set mandatory macOS Silicon options BEFORE mpv_initialize
    // As specified in technical directives:

    // Video output - MUST use libmpv for Render API (NOT --wid!)
    mpv_set_option_string(_mpv, "vo", "libmpv");

    // Hardware decoding - VideoToolbox for Apple Silicon
    mpv_set_option_string(_mpv, "hwdec", "videotoolbox");

    // GPU API - Vulkan via MoltenVK
    mpv_set_option_string(_mpv, "gpu-api", "vulkan");
    mpv_set_option_string(_mpv, "gpu-context", "macvk");

    // Quality profile
    mpv_set_option_string(_mpv, "profile", "high-quality");

    // Avoid expensive pixel format conversions
    mpv_set_option_string(_mpv, "videotoolbox-format", "nv12");

    // Disable OSD (we have our own SwiftUI controls)
    mpv_set_option_string(_mpv, "osd-level", "0");

    // Keep player open for episode navigation
    mpv_set_option_string(_mpv, "keep-open", "yes");

    // Initialize mpv
    int result = mpv_initialize(_mpv);
    if (result < 0) {
        if (error) {
            *error = [NSError errorWithDomain:MPVClientErrorDomain
                                        code:MPVClientErrorCodeInitializeFailed
                                    userInfo:@{NSLocalizedDescriptionKey:
                                        [NSString
    stringWithFormat:@"mpv_initialize failed: %s", mpv_error_string(result)]}];
        }
        mpv_terminate_destroy(_mpv);
        _mpv = NULL;
        return NO;
    }

    _isInitialized = YES;
    */

    // Placeholder for now
    if (error) {
      *error = [NSError errorWithDomain:MPVClientErrorDomain
                                   code:MPVClientErrorCodeCreateFailed
                               userInfo:@{
                                 NSLocalizedDescriptionKey :
                                     @"libmpv.xcframework not yet integrated"
                               }];
    }
    return NO;

  } @finally {
    [_lock unlock];
  }
}

- (void)destroy {
  [_lock lock];
  @try {
    /*
    if (_mpv) {
        mpv_terminate_destroy(_mpv);
        _mpv = NULL;
    }
    */
    _mpv = NULL;
    _isInitialized = NO;
  } @finally {
    [_lock unlock];
  }
}

#pragma mark - Options

- (void)setOptionString:(NSString *)value forName:(NSString *)name {
  [_lock lock];
  @try {
    if (!_mpv || _isInitialized)
      return; // Must set before initialize
              // mpv_set_option_string(_mpv, name.UTF8String, value.UTF8String);
  } @finally {
    [_lock unlock];
  }
}

- (void)setOptionInt:(int64_t)value forName:(NSString *)name {
  [_lock lock];
  @try {
    if (!_mpv || _isInitialized)
      return;
    // mpv_set_option(_mpv, name.UTF8String, MPV_FORMAT_INT64, &value);
  } @finally {
    [_lock unlock];
  }
}

- (void)setOptionDouble:(double)value forName:(NSString *)name {
  [_lock lock];
  @try {
    if (!_mpv || _isInitialized)
      return;
    // mpv_set_option(_mpv, name.UTF8String, MPV_FORMAT_DOUBLE, &value);
  } @finally {
    [_lock unlock];
  }
}

#pragma mark - Properties

- (BOOL)setPropertyString:(NSString *)value forName:(NSString *)name {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return NO;
    // int result = mpv_set_property_string(_mpv, name.UTF8String,
    // value.UTF8String); return result >= 0;
    return NO;
  } @finally {
    [_lock unlock];
  }
}

- (nullable NSString *)getPropertyString:(NSString *)name {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return nil;
    // char *value = mpv_get_property_string(_mpv, name.UTF8String);
    // if (value) {
    //     NSString *result = [NSString stringWithUTF8String:value];
    //     mpv_free(value);
    //     return result;
    // }
    return nil;
  } @finally {
    [_lock unlock];
  }
}

- (BOOL)setPropertyInt:(int64_t)value forName:(NSString *)name {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return NO;
    // int result = mpv_set_property(_mpv, name.UTF8String, MPV_FORMAT_INT64,
    // &value); return result >= 0;
    return NO;
  } @finally {
    [_lock unlock];
  }
}

- (int64_t)getPropertyInt:(NSString *)name defaultValue:(int64_t)defaultValue {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return defaultValue;
    // int64_t value = 0;
    // int result = mpv_get_property(_mpv, name.UTF8String, MPV_FORMAT_INT64,
    // &value); return result >= 0 ? value : defaultValue;
    return defaultValue;
  } @finally {
    [_lock unlock];
  }
}

- (BOOL)setPropertyDouble:(double)value forName:(NSString *)name {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return NO;
    // int result = mpv_set_property(_mpv, name.UTF8String, MPV_FORMAT_DOUBLE,
    // &value); return result >= 0;
    return NO;
  } @finally {
    [_lock unlock];
  }
}

- (double)getPropertyDouble:(NSString *)name defaultValue:(double)defaultValue {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return defaultValue;
    // double value = 0;
    // int result = mpv_get_property(_mpv, name.UTF8String, MPV_FORMAT_DOUBLE,
    // &value); return result >= 0 ? value : defaultValue;
    return defaultValue;
  } @finally {
    [_lock unlock];
  }
}

- (BOOL)setPropertyBool:(BOOL)value forName:(NSString *)name {
  return [self setPropertyString:(value ? @"yes" : @"no") forName:name];
}

- (BOOL)getPropertyBool:(NSString *)name defaultValue:(BOOL)defaultValue {
  NSString *value = [self getPropertyString:name];
  if (!value)
    return defaultValue;
  return [value isEqualToString:@"yes"];
}

#pragma mark - Commands

- (BOOL)command:(NSString *)command {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return NO;
    // int result = mpv_command_string(_mpv, command.UTF8String);
    // return result >= 0;
    return NO;
  } @finally {
    [_lock unlock];
  }
}

- (void)commandAsync:(NSString *)command replyUserdata:(uint64_t)replyUserdata {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return;
    // Convert command to args array and use mpv_command_async
  } @finally {
    [_lock unlock];
  }
}

- (BOOL)commandWithArgs:(NSArray<NSString *> *)args {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return NO;

    // Build C string array
    // const char **cArgs = malloc((args.count + 1) * sizeof(char *));
    // for (NSUInteger i = 0; i < args.count; i++) {
    //     cArgs[i] = args[i].UTF8String;
    // }
    // cArgs[args.count] = NULL;
    //
    // int result = mpv_command(_mpv, cArgs);
    // free(cArgs);
    // return result >= 0;
    return NO;
  } @finally {
    [_lock unlock];
  }
}

#pragma mark - Events

- (void)observeProperty:(NSString *)name
          replyUserdata:(uint64_t)replyUserdata
                 format:(int)format {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return;
    // mpv_observe_property(_mpv, replyUserdata, name.UTF8String, format);
  } @finally {
    [_lock unlock];
  }
}

- (void)unobserveProperty:(uint64_t)replyUserdata {
  [_lock lock];
  @try {
    if (!_mpv || !_isInitialized)
      return;
    // mpv_unobserve_property(_mpv, replyUserdata);
  } @finally {
    [_lock unlock];
  }
}

#pragma mark - Internal

- (void *_Nullable)rawHandle {
  return _mpv;
}

@end
