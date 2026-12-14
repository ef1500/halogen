-- Pipelined Carryless Multiply Unit
-- Engineer: Christopher J. Cole

library ieee;
use ieee.std_logic_1164.all;
use ieee.math_real.all;
use ieee.numeric_std.all;

entity clmul32 is
    generic (
        WIDTH    : positive := 32;
        ALT_EDGE : boolean  := false
    );
    port (
        clk : in std_logic;
        en : in std_logic;
        a : in std_logic_vector(WIDTH-1 downto 0);
        b : in std_logic_vector(WIDTH-1 downto 0);
        clmull : out std_logic_vector(WIDTH-1 downto 0);
        clmulh : out std_logic_vector(WIDTH-1 downto 0);
        clmulr : out std_logic_vector(WIDTH-1 downto 0)
    );
end entity clmul32;

architecture rtl of clmul32 is
    -- functions
    function node_width(l : natural) return positive is
    begin
        return WIDTH + 2**l - 1;
    end function;

    function base(l : positive) return natural is
        variable s : natural := 0;
    begin
        for k in 1 to l-1 loop
            s := s + (WIDTH / 2**k) * node_width(k);
        end loop;
        return s;
    end function;

    -- Set the number of logic levels.
    constant LEVELS : positive := positive(ceil(log2(real(WIDTH))));
    constant RESULT : natural := base(LEVELS);

    -- every bit of stage is a register output
    signal stage : std_logic_vector(base(LEVELS+1)-1 downto 0);

    signal clk_n : std_logic;

begin

    -- invert clock for parity
    clk_n <= not clk;

    -- Create XORPressors, FLOOR(WIDTH/2) of them
    xorpressors : for j in 0 to WIDTH/2 - 1 generate
        constant O : natural := j * node_width(1);
        signal nextn : std_logic_vector(WIDTH downto 0);
    begin
        nextn(0) <= a(0) and b(2*j);
        nextn(WIDTH) <= a(WIDTH-1) and b(2*j+1);

        pairs : for i in 0 to WIDTH/2 - 2 generate
            xorpress : entity work.xorp
                port map (
                    a0 => a(2*i+1) and b(2*j),
                    a1 => a(2*i+2) and b(2*j),
                    b0 => a(2*i) and b(2*j+1),
                    b1 => a(2*i+1) and b(2*j+1),
                    x0 => nextn(2*i+1),
                    x1 => nextn(2*i+2)
                );
        end generate;

        -- lonexor
        nextn(WIDTH-1) <= (a(WIDTH-1) and b(2*j)) xor (a(WIDTH-2) and b(2*j+1));

        -- pipeline (level 1 is always rising edge)
        pipereg : entity work.generic_register
            generic map (N => WIDTH + 1)
            port map (
                clk => clk, reset => '0', enable => en,
                data => nextn,
                qout => stage(O + WIDTH downto O)
            );
    end generate;

    -- Next Layer
    upper : for l in 2 to LEVELS generate
        nodes : for j in 0 to WIDTH/2**l - 1 generate
            constant W_IN  : positive := node_width(l-1);
            constant W_OUT : positive := node_width(l);
            constant S     : positive := 2**(l-1);         -- hi child's shift
            constant LO    : natural  := base(l-1) + 2*j*W_IN;
            constant HI    : natural  := LO + W_IN;
            constant O     : natural  := base(l) + j*W_OUT;
            signal nxt : std_logic_vector(W_OUT-1 downto 0);
        begin
            -- low S bits: only the lo child reaches here
            nxt(S-1 downto 0) <= stage(LO+S-1 downto LO);
            -- top S bits: only the hi child reaches here
            nxt(W_OUT-1 downto W_IN) <= stage(HI+W_IN-1 downto HI+W_IN-S);

            pairs : for i in 0 to WIDTH/2 - 2 generate
                xorpress : entity work.xorp
                    port map (
                        a0 => stage(LO + S + 2*i),
                        a1 => stage(LO + S + 2*i + 1),
                        b0 => stage(HI + 2*i),
                        b1 => stage(HI + 2*i + 1),
                        x0 => nxt(S + 2*i),
                        x1 => nxt(S + 2*i + 1)
                    );
            end generate;

            nxt(W_IN-1) <= stage(LO + W_IN-1) xor stage(HI + W_IN-1-S);

            -- with ALT_EDGE, even levels latch on the falling edge
            edge : if ALT_EDGE and l mod 2 = 0 generate
                node_reg : entity work.generic_register
                    generic map (N => W_OUT)
                    port map (
                        clk => clk_n, reset => '0', enable => en,
                        data => nxt,
                        qout => stage(O + W_OUT-1 downto O)
                    );
            else generate
                node_reg : entity work.generic_register
                    generic map (N => W_OUT)
                    port map (
                        clk => clk, reset => '0', enable => en,
                        data => nxt,
                        qout => stage(O + W_OUT-1 downto O)
                    );
            end generate;
        end generate;
    end generate;

    -- outputs are slices of the last register
    clmull <= stage(RESULT + WIDTH-1 downto RESULT);
    clmulh <= '0' & stage(RESULT + 2*WIDTH-2 downto RESULT + WIDTH);
    clmulr <= stage(RESULT + 2*WIDTH-2 downto RESULT + WIDTH-1);

end architecture rtl;