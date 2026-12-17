//
//  USIMBridge.m
//  Alix32Emulator
//
//  Created by Laurent Favard on 30/11/2026.
//


#import "USIMBridge.h"
#include "mc6809.h"
#include <memory>
#include <vector>
#include <algorithm>

enum class AlixInterruptType {
    nmi,
    irq,
    firq
};

class AlixPeriodicTimer : public ActiveDevice {
public:
    static constexpr uint32_t cpuFrequencyHz = 1'000'000;
    static constexpr uint32_t interruptFrequencyHz = 60;
    static constexpr uint32_t cyclesPerInterrupt =
        (cpuFrequencyHz + interruptFrequencyHz / 2) / interruptFrequencyHz;

    void setEnabled(bool value) {
        enabled = value;
        elapsedCycles = 0;
        interruptPending = false;
    }

    void setInterruptType(AlixInterruptType value) {
        if (interruptType != value) {
            interruptType = value;
            elapsedCycles = 0;
            interruptPending = false;
        }
    }

    bool isPendingFor(AlixInterruptType type) const {
        return enabled && interruptPending && interruptType == type;
    }

    void acknowledge() {
        interruptPending = false;
    }

    void reset() override {
        elapsedCycles = 0;
        interruptPending = false;
    }

    void tick(uint8_t cycles) override {
        if (!enabled) {
            return;
        }

        elapsedCycles += cycles;
        if (elapsedCycles >= cyclesPerInterrupt) {
            elapsedCycles %= cyclesPerInterrupt;
            interruptPending = true;
        }
    }

private:
    bool enabled = false;
    bool interruptPending = false;
    uint32_t elapsedCycles = 0;
    AlixInterruptType interruptType = AlixInterruptType::irq;
};

// Sous-classe de mc6809 pour accéder aux registres protected sans modifier USIM
class Alix6809 : public mc6809 {
private:
    std::shared_ptr<AlixPeriodicTimer> timer;

public:
    explicit Alix6809(const std::shared_ptr<AlixPeriodicTimer>& timerDevice) : timer(timerDevice) {
        NMI.bind([this] { return !this->timer->isPendingFor(AlixInterruptType::nmi); });
        IRQ.bind([this] { return !this->timer->isPendingFor(AlixInterruptType::irq); });
        FIRQ.bind([this] { return !this->timer->isPendingFor(AlixInterruptType::firq); });
    }

    MC6809Registers dumpRegisters() const {
        MC6809Registers regs;
        regs.pc = pc;
        regs.u  = u;
        regs.s  = s;
        regs.x  = x;
        regs.y  = y;
        regs.a  = a;
        regs.b  = b;
        regs.dp = dp;
        regs.cc = cc; // Note : si cc est un Byte direct dans votre mc6809.h, utilisez `cc`
        return regs;
    }

protected:
    void do_nmi() override {
        mc6809::do_nmi();
        timer->acknowledge();
    }

    void do_irq() override {
        mc6809::do_irq();
        timer->acknowledge();
    }

    void do_firq() override {
        mc6809::do_firq();
        timer->acknowledge();
    }
};

// 1. Périphérique série (ACIA 6850) mappé en $BC00 - $BC01
class AlixSerialDevice : public GenericMemory {
public:
    __weak id<USIMSerialDelegate> delegate;
    uint8_t rxData = 0;
    bool rxReady = false;

    AlixSerialDevice() : GenericMemory(2) {}

    Byte read(Word offset) override {
        if (offset == 0) {
            // Bit 1 (0x02) = TDRE prêt à émettre | Bit 0 (0x01) = RDRF caractère reçu
            return 0x02 | (rxReady ? 0x01 : 0x00);
        } else {
            rxReady = false;
            return rxData;
        }
    }

    void write(Word offset, Byte val) override {
        if (offset == 0) {
            if ((val & 0x03) == 0x03) {
                rxReady = false;
            }
        } else if (offset == 1 && delegate) {
            [delegate didTransmitByte:val];
        }
    }
};

// 2. ROM personnalisée de 16 Ko ($C000 - $FFFF) en lecture seule
class AlixROM : public GenericMemory {
public:
    std::vector<Byte> data;

    AlixROM(const uint8_t *bytes, size_t len) : GenericMemory(0x4000), data(0x4000, 0xFF) {
        replaceContents(bytes, len);
    }

    void replaceContents(const uint8_t *bytes, size_t len) {
        std::fill(data.begin(), data.end(), 0xFF);
        if (bytes != nullptr && len > 0) {
            memcpy(data.data(), bytes, std::min(len, size_t(0x4000)));
        }
    }

    Byte read(Word offset) override {
        return data[offset];
    }

    void write(Word offset, Byte val) override {
        // Lecture seule : on ignore toute tentative d'écriture en ROM
    }
};

@implementation USIMBridge {
    std::unique_ptr<Alix6809> _cpu;
    std::shared_ptr<AlixPeriodicTimer> _timer;
    std::shared_ptr<RAM> _ram;
    std::shared_ptr<AlixROM> _rom;
    std::shared_ptr<AlixSerialDevice> _serial;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _timer = std::make_shared<AlixPeriodicTimer>();
        _cpu = std::make_unique<Alix6809>(_timer);
        _cpu->attach(_timer);
        
        // RAM : 32 Ko ($0000 - $7FFF)
        _ram = std::make_shared<RAM>(0x8000);
        _cpu->attach(_ram, 0x0000, ~0x7FFF);
        
        // ACIA 6850 : $BC00 - $BC01
        _serial = std::make_shared<AlixSerialDevice>();
        _cpu->attach(_serial, 0xBC00, ~0x0001);
    }
    return self;
}

- (void)setDelegate:(id<USIMSerialDelegate>)delegate {
    _delegate = delegate;
    _serial->delegate = delegate;
}

- (void)loadROM:(NSData *)romData atAddress:(uint16_t)address {
    const uint8_t *bytes = (const uint8_t *)romData.bytes;
    if (_rom) {
        _rom->replaceContents(bytes, romData.length);
    } else {
        _rom = std::make_shared<AlixROM>(bytes, romData.length);
        _cpu->attach(_rom, 0xC000, ~0x3FFF);
    }
}

- (void)reset {
    _cpu->reset();
    uint8_t hi = _cpu->read(0xFFFE);
    uint8_t lo = _cpu->read(0xFFFF);
    NSLog(@"Vecteur RESET ($FFFE-$FFFF) = $%02X%02X", hi, lo);
}

- (void)stepInstructions:(NSInteger)count {
    for (NSInteger i = 0; i < count; i++) {
        _cpu->tick();
    }
}

- (void)setTimerEnabled:(BOOL)enabled {
    _timer->setEnabled(enabled);
}

- (void)setTimerInterruptType:(USIMTimerInterruptType)type {
    switch (type) {
        case USIMTimerInterruptTypeNMI:
            _timer->setInterruptType(AlixInterruptType::nmi);
            break;
        case USIMTimerInterruptTypeFIRQ:
            _timer->setInterruptType(AlixInterruptType::firq);
            break;
        case USIMTimerInterruptTypeIRQ:
        default:
            _timer->setInterruptType(AlixInterruptType::irq);
            break;
    }
}

- (void)receiveSerialByte:(uint8_t)byte {
    _serial->rxData = byte;
    _serial->rxReady = true;
}

- (MC6809Registers)getRegisters {
    return _cpu->dumpRegisters();
}

- (NSData *)readBytesAtAddress:(uint16_t)address length:(NSUInteger)length {
    NSMutableData *data = [NSMutableData dataWithLength:length];
    uint8_t *buffer = (uint8_t *)data.mutableBytes;
    for (NSUInteger i = 0; i < length; i++) {
        // Note : éviter de déclencher une lecture destructive sur l'ACIA ($BC01) lors d'un désassemblage
        uint16_t addr = (uint16_t)(address + i);
        if ((addr & 0xFFFE) == 0xBC00) {
            buffer[i] = 0x00;
        } else {
            buffer[i] = _cpu->read(addr);
        }
    }
    return data;
}

- (void)writeByte:(uint8_t)byte atAddress:(uint16_t)address {
    // Protéger l'ACIA ($BC00-$BC01) contre une écriture accidentelle depuis l'inspecteur
    if ((address & 0xFFFE) != 0xBC00) {
        _cpu->write(address, byte);
    }
}

@end
