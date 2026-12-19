#include "mc6821.h"

Byte mc6821::read(Word offset)
{
	switch (offset & 0x03) {
		case 0:
			if (control_a & 0x04) {
				return (input_a & ~direction_a) | (output_a & direction_a);
			}
			return direction_a;
		case 1:
			return control_a;
		case 2:
			if (control_b & 0x04) {
				return (input_b & ~direction_b) | (output_b & direction_b);
			}
			return direction_b;
		case 3:
			return control_b;
	}
	return 0xff;
}

void mc6821::write(Word offset, Byte value)
{
	switch (offset & 0x03) {
		case 0:
			if (control_a & 0x04) {
				output_a = value;
			} else {
				direction_a = value;
			}
			break;
		case 1:
			control_a = value & 0x3f;
			break;
		case 2:
			if (control_b & 0x04) {
				output_b = value;
			} else {
				direction_b = value;
			}
			break;
		case 3:
			control_b = value & 0x3f;
			break;
	}
}

void mc6821::reset()
{
	output_a = 0;
	direction_a = 0;
	control_a = 0;
	output_b = 0;
	direction_b = 0;
	control_b = 0;
}

void mc6821::set_port_a_input(Byte value)
{
	input_a = value;
}

void mc6821::set_port_b_input(Byte value)
{
	input_b = value;
}

Byte mc6821::port_a_direction() const
{
	return direction_a;
}

Byte mc6821::port_a_input() const
{
	return input_a;
}

Byte mc6821::port_a_output() const
{
	return output_a & direction_a;
}

Byte mc6821::port_b_direction() const
{
	return direction_b;
}

Byte mc6821::port_b_input() const
{
	return input_b;
}

Byte mc6821::port_b_output() const
{
	return output_b & direction_b;
}
