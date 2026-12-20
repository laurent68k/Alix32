//
//  USIMBridge.m
//  Alix32Emulator
//
//  Created by Laurent Favard on 30/11/2026.
//


#import "USIMBridge.h"
#include "mc6809.h"
#include "../Components/mc6821.h"
#include <deque>
#include <memory>
#include <vector>
#include <utility>
#include <algorithm>
#include <cstring>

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

// ACIA 6850, mapped to the address range configured by the hardware profile
class AlixSerialDevice : public GenericMemory {
public:
    __weak id<USIMSerialDelegate> delegate;
    Word address;
    uint8_t rxData = 0;
    std::deque<uint8_t> rxQueue;

    explicit AlixSerialDevice(Word baseAddress) : GenericMemory(2), address(baseAddress) {}

    void receive(uint8_t byte) {
        rxQueue.push_back(byte);
    }

    void resetReceiver() {
        rxQueue.clear();
    }

    Byte read(Word offset) override {
        if (offset == 0) {
            // Bit 1 (0x02) = TDRE prêt à émettre | Bit 0 (0x01) = RDRF caractère reçu
            return 0x02 | (rxQueue.empty() ? 0x00 : 0x01);
        } else {
            if (!rxQueue.empty()) {
                rxData = rxQueue.front();
                rxQueue.pop_front();
            }
            return rxData;
        }
    }

    void write(Word offset, Byte val) override {
        if (offset == 0) {
            if ((val & 0x03) == 0x03) {
                resetReceiver();
            }
        } else if (offset == 1 && delegate) {
            [delegate didTransmitByte:val];
        }
    }
};

// ROM configured by the hardware profile, initialized to 0xFF and read-only
class AlixROM : public GenericMemory {
public:
    std::vector<Byte> data;

    explicit AlixROM(size_t size) : GenericMemory(size), data(size, 0xFF) {
    }

    AlixROM(const uint8_t *bytes, size_t len, size_t size) : AlixROM(size) {
        replaceContents(bytes, len);
    }

    void replaceContents(const uint8_t *bytes, size_t len) {
        std::fill(data.begin(), data.end(), 0xFF);
        if (bytes != nullptr && len > 0) {
            memcpy(data.data(), bytes, std::min(len, data.size()));
        }
    }

    Byte read(Word offset) override {
        return data[offset];
    }

    void write(Word offset, Byte val) override {
        // Lecture seule : on ignore toute tentative d'écriture en ROM
    }
};

@implementation USIMPIAState

- (instancetype)initWithAddress:(uint16_t)address
                 portADirection:(uint8_t)portADirection
                     portAInput:(uint8_t)portAInput
                    portAOutput:(uint8_t)portAOutput
                 portBDirection:(uint8_t)portBDirection
                     portBInput:(uint8_t)portBInput
                    portBOutput:(uint8_t)portBOutput {
    self = [super init];
    if (self) {
        _address = address;
        _portADirection = portADirection;
        _portAInput = portAInput;
        _portAOutput = portAOutput;
        _portBDirection = portBDirection;
        _portBInput = portBInput;
        _portBOutput = portBOutput;
    }
    return self;
}

@end

@implementation USIMBridge {
    std::unique_ptr<Alix6809> _cpu;
    std::shared_ptr<AlixPeriodicTimer> _timer;
    std::shared_ptr<RAM> _ram;
    std::shared_ptr<AlixROM> _rom;
    std::shared_ptr<AlixSerialDevice> _serial;
    std::vector<std::pair<Word, std::shared_ptr<mc6821>>> _pias;
    Word _romBase;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _timer = std::make_shared<AlixPeriodicTimer>();
        _cpu = std::make_unique<Alix6809>(_timer);
        _cpu->attach(_timer);
    }
    return self;
}

- (BOOL)configureHardware:(NSArray<NSDictionary<NSString *, id> *> *)devices
                    error:(NSError * _Nullable * _Nullable)error {
    NSError *(^configurationError)(NSString *) = ^NSError *(NSString *message) {
        return [NSError errorWithDomain:@"Alix32HardwareConfiguration"
                                   code:1
                               userInfo:@{NSLocalizedDescriptionKey: message}];
    };

    std::shared_ptr<RAM> ram;
    std::shared_ptr<AlixROM> rom;
    std::shared_ptr<AlixSerialDevice> serial;
    std::vector<std::pair<Word, std::shared_ptr<mc6821>>> pias;
    Word romBase = 0;
    struct Mapping {
        MappedDevice::shared_ptr device;
        Word base;
        Word mask;
    };
    std::vector<Mapping> mappings;

    for (NSDictionary<NSString *, id> *device in devices) {
        NSString *type = device[@"type"];
        NSNumber *addressValue = device[@"address"];
        if (![type isKindOfClass:NSString.class] ||
            ![addressValue isKindOfClass:NSNumber.class]) {
            if (error) *error = configurationError(@"Un composant ne contient pas de type ou d’adresse valide.");
            return NO;
        }

        unsigned long address = addressValue.unsignedLongValue;
        if (address > 0xFFFF) {
            if (error) *error = configurationError(@"L’adresse d’un composant dépasse l’espace 16 bits.");
            return NO;
        }

        if ([type isEqualToString:@"RAM"] || [type isEqualToString:@"ROM"]) {
            NSNumber *sizeValue = device[@"size"];
            unsigned long size = [sizeValue isKindOfClass:NSNumber.class] ? sizeValue.unsignedLongValue : 0;
            if (size == 0 || size > 0x10000 || (size & (size - 1)) != 0 ||
                address % size != 0 || address + size > 0x10000) {
                if (error) *error = configurationError(@"La taille ou l’adresse d’une mémoire est invalide.");
                return NO;
            }
            Word mask = static_cast<Word>(~(size - 1));
            if ([type isEqualToString:@"RAM"]) {
                if (ram) {
                    if (error) *error = configurationError(@"Une seule RAM est actuellement prise en charge.");
                    return NO;
                }
                ram = std::make_shared<RAM>(size);
                mappings.push_back({ram, static_cast<Word>(address), mask});
            } else {
                if (rom) {
                    if (error) *error = configurationError(@"Une seule ROM est actuellement prise en charge.");
                    return NO;
                }
                rom = std::make_shared<AlixROM>(size);
                romBase = static_cast<Word>(address);
                mappings.push_back({rom, romBase, mask});
            }
        } else if ([type isEqualToString:@"MC6850"]) {
            if (serial || device[@"size"] != nil || (address & 1) != 0 || address + 2 > 0x10000) {
                if (error) *error = configurationError(@"La configuration du MC6850 est invalide ou dupliquée.");
                return NO;
            }
            serial = std::make_shared<AlixSerialDevice>(static_cast<Word>(address));
            mappings.push_back({serial, static_cast<Word>(address), static_cast<Word>(~0x0001)});
        } else if ([type isEqualToString:@"MC6821"]) {
            if (device[@"size"] != nil || (address & 3) != 0 || address + 4 > 0x10000) {
                if (error) *error = configurationError(@"La configuration du MC6821 est invalide.");
                return NO;
            }
            Word base = static_cast<Word>(address);
            auto pia = std::make_shared<mc6821>();
            pias.push_back({base, pia});
            mappings.push_back({pia, base, static_cast<Word>(~0x0003)});
        } else {
            continue;
        }
    }

    if (!rom) {
        if (error) *error = configurationError(@"La configuration doit contenir une ROM.");
        return NO;
    }

    _cpu = std::make_unique<Alix6809>(_timer);
    _cpu->attach(_timer);
    for (const Mapping& mapping : mappings) {
        _cpu->attach(mapping.device, mapping.base, mapping.mask);
    }
    _ram = std::move(ram);
    _rom = std::move(rom);
    _romBase = romBase;
    _serial = std::move(serial);
    _pias = std::move(pias);
    if (_serial) {
        _serial->delegate = self.delegate;
    }
    return YES;
}

- (void)setDelegate:(id<USIMSerialDelegate>)delegate {
    _delegate = delegate;
    if (_serial) {
        _serial->delegate = delegate;
    }
}

- (NSArray<USIMPIAState *> *)getMC6821States {
    NSMutableArray<USIMPIAState *> *states = [NSMutableArray arrayWithCapacity:_pias.size()];
    for (const auto& entry : _pias) {
        const auto& pia = entry.second;
        [states addObject:[[USIMPIAState alloc]
            initWithAddress:entry.first
            portADirection:pia->port_a_direction()
            portAInput:pia->port_a_input()
            portAOutput:pia->port_a_output()
            portBDirection:pia->port_b_direction()
            portBInput:pia->port_b_input()
            portBOutput:pia->port_b_output()]];
    }
    return states;
}

- (BOOL)setMC6821InputsAtAddress:(uint16_t)address
                           portA:(uint8_t)portA
                           portB:(uint8_t)portB {
    for (const auto& entry : _pias) {
        if (entry.first == address) {
            entry.second->set_port_a_input(portA);
            entry.second->set_port_b_input(portB);
            return YES;
        }
    }
    return NO;
}

- (void)loadROM:(NSData *)romData atAddress:(uint16_t)address {
    const uint8_t *bytes = (const uint8_t *)romData.bytes;
    if (_rom && address == _romBase) {
        _rom->replaceContents(bytes, romData.length);
    } else {
        NSLog(@"Erreur : aucune ROM configurée à l’adresse $%04X", address);
    }
}

- (void)reset {
    _cpu->reset();
    if (_serial) {
        _serial->resetReceiver();
    }
    for (const auto& entry : _pias) {
        entry.second->reset();
    }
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
    if (_serial) {
        _serial->receive(byte);
    }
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
        if (_serial && addr >= _serial->address && addr < _serial->address + 2) {
            buffer[i] = 0x00;
        } else {
            buffer[i] = _cpu->read(addr);
        }
    }
    return data;
}

- (void)writeByte:(uint8_t)byte atAddress:(uint16_t)address {
    if (!_serial || address < _serial->address || address >= _serial->address + 2) {
        _cpu->write(address, byte);
    }
}

@end
