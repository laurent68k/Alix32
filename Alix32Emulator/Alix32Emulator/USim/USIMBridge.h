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

// Structure contenant l'état complet des registres du MC6809
typedef struct {
    uint16_t pc;
    uint16_t u;
    uint16_t s;
    uint16_t x;
    uint16_t y;
    uint8_t  a;
    uint8_t  b;
    uint8_t  dp;
    uint8_t  cc;
} MC6809Registers;

typedef NS_ENUM(NSInteger, USIMTimerInterruptType) {
    USIMTimerInterruptTypeNMI,
    USIMTimerInterruptTypeIRQ,
    USIMTimerInterruptTypeFIRQ
};

@protocol USIMSerialDelegate <NSObject>
- (void)didTransmitByte:(uint8_t)byte;
@end

@interface USIMBridge : NSObject

@property (nonatomic, weak, nullable) id<USIMSerialDelegate> delegate;

- (void)loadROM:(NSData *)romData atAddress:(uint16_t)address;
- (BOOL)configureHardware:(NSArray<NSDictionary<NSString *, id> *> *)devices
                    error:(NSError * _Nullable * _Nullable)error;
- (void)reset;
- (void)stepInstructions:(NSInteger)count;
- (void)setTimerEnabled:(BOOL)enabled;
- (void)setTimerInterruptType:(USIMTimerInterruptType)type;
- (void)receiveSerialByte:(uint8_t)byte;
- (MC6809Registers)getRegisters;
- (NSData *)readBytesAtAddress:(uint16_t)address length:(NSUInteger)length;
- (void)writeByte:(uint8_t)byte atAddress:(uint16_t)address;

@end

NS_ASSUME_NONNULL_END


#endif /* USIMBridge_h */
