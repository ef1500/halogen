-- 3:2 compressor
-- basically an adder

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tripress is
    port(
        a: in std_logic;
        b: in std_logic;
        c: in std_logic;
        x0: out std_logic;
        x1: out std_logic
    );
end entity tripress;

architecture rtl of tripress is
begin
    -- this is really all it is.
    -- basically just a full adder lol
    x0 <= a xor b xor c;
    -- use a xor b instead of x0 here to avoid
    -- nonsense
    x1 <= (a and b) or (c and (a xor b));
end architecture rtl;