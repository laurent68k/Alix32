#pragma once

#include "../USim/device.h"

class mc6821 : public MappedDevice {
private:
	Byte output_a = 0;
	Byte direction_a = 0;
	Byte control_a = 0;
	Byte input_a = 0xff;

	Byte output_b = 0;
	Byte direction_b = 0;
	Byte control_b = 0;
	Byte input_b = 0xff;

public:
	Byte read(Word offset) override;
	void write(Word offset, Byte value) override;
	void reset();

	void set_port_a_input(Byte value);
	void set_port_b_input(Byte value);

	Byte port_a_direction() const;
	Byte port_a_input() const;
	Byte port_a_output() const;
	Byte port_b_direction() const;
	Byte port_b_input() const;
	Byte port_b_output() const;
};
