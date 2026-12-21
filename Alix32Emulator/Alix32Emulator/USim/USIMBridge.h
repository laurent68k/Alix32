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

// Structure containing the complete state of the MC6809 registers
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

@interface USIMPIAState : NSObject
@property (nonatomic, readonly) uint16_t address;
@property (nonatomic, readonly) uint8_t portADirection;
@property (nonatomic, readonly) uint8_t portAInput;
@property (nonatomic, readonly) uint8_t portAOutput;
@property (nonatomic, readonly) uint8_t portBDirection;
@property (nonatomic, readonly) uint8_t portBInput;
@property (nonatomic, readonly) uint8_t portBOutput;

- (instancetype)initWithAddress:(uint16_t)address
                 portADirection:(uint8_t)portADirection
                     portAInput:(uint8_t)portAInput
                    portAOutput:(uint8_t)portAOutput
                 portBDirection:(uint8_t)portBDirection
                     portBInput:(uint8_t)portBInput
                    portBOutput:(uint8_t)portBOutput NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
@end

typedef NS_ENUM(NSInteger, USIMTimerInterruptType) {
    USIMTimerInterruptTypeNMI,
    USIMTimerInterruptTypeIRQ,
    USIMTimerInterruptTypeFIRQ
};

@protocol USIMSerialDelegate <NSObject>
- (void)didTransmitByte:(uint8_t)byte fromAddress:(uint16_t)address;
@end

@interface USIMBridge : NSObject

@property (nonatomic, weak, nullable) id<USIMSerialDelegate> delegate;

- (void)loadROM:(NSData *)romData atAddress:(uint16_t)address;
- (BOOL)configureHardware:(NSArray<NSDictionary<NSString *, id> *> *)devices
                    error:(NSError * _Nullable * _Nullable)error;
- (NSArray<USIMPIAState *> *)getMC6821States;
- (BOOL)setMC6821InputsAtAddress:(uint16_t)address
                           portA:(uint8_t)portA
                           portB:(uint8_t)portB
    NS_SWIFT_NAME(setMC6821Inputs(atAddress:portA:portB:));
- (void)reset;
- (void)stepInstructions:(NSInteger)count;
- (void)setTimerEnabled:(BOOL)enabled;
- (void)setTimerInterruptType:(USIMTimerInterruptType)type;
- (void)receiveSerialByte:(uint8_t)byte atAddress:(uint16_t)address;
- (MC6809Registers)getRegisters;
- (NSData *)readBytesAtAddress:(uint16_t)address length:(NSUInteger)length;
- (void)writeByte:(uint8_t)byte atAddress:(uint16_t)address;

@end

NS_ASSUME_NONNULL_END


#endif /* USIMBridge_h */
