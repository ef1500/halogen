-- Generic Register
-- Engineer: Christopher J. Cole

library ieee;
use ieee.std_logic_1164.all;

entity generic_register is
    generic(N: integer := 4);
    port(
        clk, reset, enable: in std_logic;
        data: in std_logic_vector((N-1) downto 0);
        qout: out std_logic_vector((N-1) downto 0)
    );
end generic_register;

architecture arch of generic_register is
    -- Create internal signals
    -- q_i is the actual storage
    signal q_i, next_q_i : std_logic_vector((N-1) downto 0);
    signal zero : std_logic_vector((N-1) downto 0) := (others => '0');
    signal ctrl : std_logic_vector(1 downto 0);
begin
    --internal q changes on rising edge of the clock
    q_i <= next_q_i when rising_edge(clk);

    -- create the vector of the reset and enable values
    ctrl <= reset & enable;

    with ctrl select next_q_i <=
        q_i when "00",
        data when "01",
        (others => '0') when others;

    -- drive qout
    qout <= q_i;

end arch;