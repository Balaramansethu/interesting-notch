#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN

/// One dance pose, field for field the numbers of `DancePose` in Dance.swift (see DanceSpec.swift for what each means).
typedef struct { float pelvisX, pelvisY, lean, headTilt, shoulderL, elbowL, shoulderR, elbowR, footLX, footLY, footRX, footRY,
                       turn, twist, bow, reachL, reachR, footLZ, footRZ; } MDDancePose;
typedef NS_ENUM(int, MDStand) { MDStandNormal, MDStandCrossed };

/// The owner's Memoji as a full-body 3D figure. Use it from one queue at a time.
@interface MemojiDancer3D : NSObject
/// The newest Memoji saved on this Mac, or nil. Only reads.
+ (nullable NSData *)memojiOnThisMac;
/// Builds the figure once. Nil, with the reason, if anything is missing. `pockets`: bit 0 right hand, bit 1 left hand.
+ (nullable instancetype)figureWithMemoji:(nullable NSData *)data pockets:(int)pockets onBlack:(BOOL)onBlack happy:(BOOL)happy error:(NSError **)error NS_SWIFT_NAME(init(memoji:pockets:onBlack:happy:));
/// The camera: half the visible height and the height at the middle, in scene units (the figure is about 132 tall, feet at -98).
- (void)frameHalfHeight:(float)half centre:(float)centre;
- (void)dance:(MDDancePose)pose;
- (void)stand:(MDStand)style bend:(float)degrees;
/// Draws the current pose on a transparent background, sizes in pixels.
- (nullable CGImageRef)newFrameWithWidth:(int)width height:(int)height CF_RETURNS_RETAINED;
@property(readonly) int triangles;
@end

NS_ASSUME_NONNULL_END
