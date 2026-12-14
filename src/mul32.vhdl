-- 32 Bit Multiplier
-- Engineer: Christopher J. Cole
-- Pipelined
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library unisim;
use unisim.vcomponents.all;
 
entity mul32 is
    generic (
        WIDTH : positive := 32
    );
    port (
        clk : in  std_logic;
        en  : in  std_logic;
        a   : in  std_logic_vector(WIDTH downto 0);
        b   : in  std_logic_vector(WIDTH downto 0);
        c   : in  std_logic_vector(WIDTH downto 0);
        lo  : out std_logic_vector(WIDTH-1 downto 0);
        hi  : out std_logic_vector(WIDTH-1 downto 0)
    );
end entity mul32;
 
architecture rtl of mul32 is
    -- OPMODE = Z(6..4) & Y(3..2) & X(1..0); X = Y = multiplier
    constant OP_C      : std_logic_vector(6 downto 0) := "0110101";  -- M + C
    constant OP_PCIN   : std_logic_vector(6 downto 0) := "0010101";  -- M + PCIN
    constant OP_PCIN17 : std_logic_vector(6 downto 0) := "1010101";  -- M + PCIN>>17
 
    constant Z48 : std_logic_vector(47 downto 0) := (others => '0');
 
    -- operand pieces, already extended to the width of the DSP port they
    -- feed, delayed in fabric: x_d(k) = x delayed k cycles
    --   AL, BL: low 17 bits, zero-extended   (25 / 18 bits)
    --   AH, BH: bits WIDTH..17, sign-extended (25 / 18 bits)
    type a25_d is array (0 to 3) of std_logic_vector(24 downto 0);
    type b18_d is array (0 to 3) of std_logic_vector(17 downto 0);
    signal al_d, ah_d : a25_d;
    signal bl_d, bh_d : b18_d;
    signal c_ext, c_d1 : std_logic_vector(47 downto 0);
 
    type a30_t is array (1 to 4) of std_logic_vector(29 downto 0);
    type b18_t is array (1 to 4) of std_logic_vector(17 downto 0);
    type p48_t is array (1 to 4) of std_logic_vector(47 downto 0);
    type op_t  is array (1 to 4) of std_logic_vector(6 downto 0);
    signal dsp_a : a30_t;
    signal dsp_b : b18_t;
    signal dsp_p, dsp_pc, dsp_pcin : p48_t;
    type c48_t is array (1 to 4) of std_logic_vector(47 downto 0);
    signal dsp_c : c48_t;
    type int_t is array (1 to 4) of integer;
    constant CREGS : int_t := (1, 0, 0, 0);
    type sl_t is array (1 to 4) of std_logic;
    signal CE_C : sl_t;
    constant OPS : op_t := (OP_C, OP_PCIN17, OP_PCIN, OP_PCIN17);
 
    type lo_t is array (0 to 3) of std_logic_vector(16 downto 0);
    signal f0_d  : lo_t;                                   -- F(16..0), from DSP1
    signal f1_d  : std_logic_vector(16 downto 0);          -- F(33..17), from DSP3
    signal f_n   : std_logic_vector(2*WIDTH-1 downto 0);
    signal f_r   : std_logic_vector(2*WIDTH-1 downto 0);
begin
    ------------------------------------------------------------------
    -- Operand pieces and their delay lines
    ------------------------------------------------------------------
    al_d(0) <= std_logic_vector(resize(unsigned(a(16 downto 0)),   25));
    ah_d(0) <= std_logic_vector(resize(signed(a(WIDTH downto 17)), 25));
    bl_d(0) <= std_logic_vector(resize(unsigned(b(16 downto 0)),   18));
    bh_d(0) <= std_logic_vector(resize(signed(b(WIDTH downto 17)), 18));
 
    dly : for k in 1 to 3 generate
        ral : entity work.generic_register
            generic map (N => 25)
            port map (clk => clk, reset => '0', enable => en,
                      data => al_d(k-1), qout => al_d(k));
        rah : entity work.generic_register
            generic map (N => 25)
            port map (clk => clk, reset => '0', enable => en,
                      data => ah_d(k-1), qout => ah_d(k));
        rbl : entity work.generic_register
            generic map (N => 18)
            port map (clk => clk, reset => '0', enable => en,
                      data => bl_d(k-1), qout => bl_d(k));
        rbh : entity work.generic_register
            generic map (N => 18)
            port map (clk => clk, reset => '0', enable => en,
                      data => bh_d(k-1), qout => bh_d(k));
    end generate;
 
    -- c meets DSP1's M register output at E3, so it enters CREG at E2.
    -- Registered already sign-extended: one flip-flop per C pin.
    c_ext <= std_logic_vector(resize(signed(c), 48));
    rc : entity work.generic_register
        generic map (N => 48)
        port map (clk => clk, reset => '0', enable => en,
                  data => c_ext, qout => c_d1);
    dsp_c(1) <= c_d1;
    CE_C <= (en, '0', '0', '0');
    dsp_c(2) <= Z48;
    dsp_c(3) <= Z48;
    dsp_c(4) <= Z48;
 
    ------------------------------------------------------------------
    -- DSP operands: A(29..25) unused by the multiplier, tied to '0'
    ------------------------------------------------------------------
    dsp_a(1) <= "00000" & al_d(0);
    dsp_b(1) <= bl_d(0);
    dsp_a(2) <= "00000" & ah_d(1);
    dsp_b(2) <= bl_d(1);
    dsp_a(3) <= "00000" & al_d(2);
    dsp_b(3) <= bh_d(2);
    dsp_a(4) <= "00000" & ah_d(3);
    dsp_b(4) <= bh_d(3);
 
    dsp_pcin(1) <= Z48;
    dsp_pcin(2) <= dsp_pc(1);
    dsp_pcin(3) <= dsp_pc(2);
    dsp_pcin(4) <= dsp_pc(3);
 
    dsps : for k in 1 to 4 generate
        dsp : DSP48E1
            generic map (
                AREG => 1, BREG => 1, ACASCREG => 1, BCASCREG => 1,
                MREG => 1, PREG => 1, CREG => CREGS(k),
                OPMODEREG => 1, ALUMODEREG => 1, INMODEREG => 1,
                CARRYINREG => 1, CARRYINSELREG => 1
            )
            port map (
                ACOUT => open, BCOUT => open, CARRYCASCOUT => open,
                CARRYOUT => open, MULTSIGNOUT => open, OVERFLOW => open,
                P => dsp_p(k), PATTERNBDETECT => open, PATTERNDETECT => open,
                PCOUT => dsp_pc(k), UNDERFLOW => open,
                A => dsp_a(k), ACIN => (others => '0'),
                ALUMODE => "0000",
                B => dsp_b(k), BCIN => (others => '0'),
                C => dsp_c(k),
                CARRYCASCIN => '0', CARRYIN => '0', CARRYINSEL => "000",
                CEA1 => '0', CEA2 => en, CEAD => '0', CEALUMODE => en,
                CEB1 => '0', CEB2 => en, CEC => CE_C(k), CECARRYIN => en,
                CECTRL => en, CED => '0', CEINMODE => en, CEM => en,
                CEP => en, CLK => clk,
                D => (others => '0'), INMODE => "00000",
                MULTSIGNIN => '0', OPMODE => OPS(k),
                PCIN => dsp_pcin(k),
                RSTA => '0', RSTALLCARRYIN => '0', RSTALUMODE => '0',
                RSTB => '0', RSTC => '0', RSTCTRL => '0', RSTD => '0',
                RSTINMODE => '0', RSTM => '0', RSTP => '0'
            );
    end generate;
 
    ------------------------------------------------------------------
    -- Line up the pieces, register F in fabric (E7)
    ------------------------------------------------------------------
    f0_d(0) <= dsp_p(1)(16 downto 0);                       -- valid after E3
    f0_dly : for k in 1 to 3 generate
        r : entity work.generic_register
            generic map (N => 17)
            port map (clk => clk, reset => '0', enable => en,
                      data => f0_d(k-1), qout => f0_d(k));
    end generate;
 
    f1_reg : entity work.generic_register                   -- DSP3 valid after E5
        generic map (N => 17)
        port map (clk => clk, reset => '0', enable => en,
                  data => dsp_p(3)(16 downto 0), qout => f1_d);
 
    f_n <= dsp_p(4)(2*WIDTH-35 downto 0) & f1_d & f0_d(3);    -- all valid after E6
 
    f_reg : entity work.generic_register
        generic map (N => 2*WIDTH)
        port map (clk => clk, reset => '0', enable => en,
                  data => f_n, qout => f_r);
 
    lo <= f_r(WIDTH-1 downto 0);
    hi <= f_r(2*WIDTH-1 downto WIDTH);
 
end architecture rtl;