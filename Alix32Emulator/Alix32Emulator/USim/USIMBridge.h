//
//  USIMBridge.h
//  Alix32Emulator
//
//  Created by Laurent Favard on 30/11/2026.
//

#ifndef USIMBridge_h
#define USIMBridge_h

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@protocol USIMSerialDelegate <NSObject>
- (void)didTransmitByte:(uint8_t)byte;
@end

@interface USIMBridge : NSObject

@property (nonatomic, weak, nullable) id<USIMSerialDelegate> delegate;

- (void)loadROM:(NSData *)romData atAddress:(uint16_t)address;
- (void)reset;
- (void)stepInstructions:(NSInteger)count;
- (void)receiveSerialByte:(uint8_t)byte;

@end

NS_ASSUME_NONNULL_END


#endif /* USIMBridge_h */
