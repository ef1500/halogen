-- Xor Compressor
-- Engineer: Christopher J. Cole
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity xorp is
    port (
        a0: in std_logic;
        a1: in std_logic;
        b0: in std_logic;
        b1: in std_logic;
        x0: out std_logic;
        x1: out std_logic
    );
end entity xorp;

architecture rtl of xorp is
begin
    x0 <= a0 xor b0;
    x1 <= a1 xor b1;
end architecture rtl;