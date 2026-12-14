-- Heavy ALU
-- Designed by Christopher J. Cole
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- 0000 - mull
-- 0001 - mulh
-- 0010 - mulh
-- 0011 - mulh
-- 0100 - fmal (fused multiply add low)
-- 0101 - fmah (fused multiply add hi) (signed x signed)
-- 0110 - fmahu (fused multiply add hi) (unsigned x unsigned)
-- 0111 - fmahsu (fused multiply add hi) (unsigned x signed)
-- 1000 - popcnt
-- 1001 - clmull
-- 1010 - clmulr
-- 1011 - clmulh
-- (NOT DONE)
-- 1100 - div (signed division)
-- 1101 - divu (unsigned division)
-- 1110 - rem (signed remainder)
-- 1111 - remu (unsigned remainder)

entity halu32 is
    generic (
        WIDTH     : positive := 32;
        LAT_CLMUL : positive := 5       -- clmul32's latency
    );
    port(
        clk      : in  std_logic;
        en       : in  std_logic;
        a        : in  std_logic_vector(WIDTH-1 downto 0);
        b        : in  std_logic_vector(WIDTH-1 downto 0);
        c        : in  std_logic_vector(WIDTH-1 downto 0);
        op       : in  std_logic_vector(3 downto 0);
        result   : out std_logic_vector(WIDTH-1 downto 0);
        zero     : out std_logic;
        done     : out std_logic_vector(2 downto 0);
        mul_res  : out std_logic_vector(WIDTH-1 downto 0);
        pop_res  : out std_logic_vector(WIDTH-1 downto 0);
        clm_res  : out std_logic_vector(WIDTH-1 downto 0)
    );
end entity halu32;
 
architecture rtl of halu32 is
    constant ALLZERO : std_logic_vector(WIDTH-1 downto 0) := (others => '0');

    -- Latency
    constant LAT_MUL : positive := 7;
    constant LAT_POP : positive := 4;
 
    -- result bus
    signal result_r: std_logic_vector(WIDTH-1 downto 0);
 
    -- carryless multiply
    signal clmull_r: std_logic_vector(WIDTH-1 downto 0);
    signal clmulh_r: std_logic_vector(WIDTH-1 downto 0);
    signal clmulr_r: std_logic_vector(WIDTH-1 downto 0);
 
    -- multiply (fused multiply add uses the same buses: c is 0 for mul)
    signal mull_r  : std_logic_vector(WIDTH-1 downto 0);
    signal mulh_r  : std_logic_vector(WIDTH-1 downto 0);
 
    -- popcount
    signal popcnt_r: std_logic_vector(WIDTH-1 downto 0);
 
    -- signs: the extension bit mul32 sees, set only for the signed reads
    signal a_sign : std_logic;
    signal b_sign : std_logic;
    signal c_sign : std_logic;
 
    -- which unit op is for
    signal sel_mul, sel_pop, sel_clm : std_logic;
 
    -- c only reaches the multiplier for the fma ops
    signal c_mul : std_logic_vector(WIDTH-1 downto 0);
 
    -- status that rides along with each unit: done bit + which output
    --   mul:   done & hi             clmul: done & op(1 downto 0)
    type mtag_t is array (0 to LAT_MUL)   of std_logic_vector(1 downto 0);
    type ptag_t is array (0 to LAT_POP)   of std_logic_vector(0 downto 0);
    type ctag_t is array (0 to LAT_CLMUL) of std_logic_vector(2 downto 0);
    signal mtag : mtag_t;
    signal ptag : ptag_t;
    signal ctag : ctag_t;
 
    signal mul_out, pop_out, clm_out : std_logic_vector(WIDTH-1 downto 0);
    signal done_n : std_logic_vector(2 downto 0);
    signal result_q : std_logic_vector(WIDTH-1 downto 0);
    signal zero_n   : std_logic_vector(0 downto 0);
    signal zero_q   : std_logic_vector(0 downto 0);
begin
 
    -- unit select
    sel_mul <= not op(3);
    sel_pop <= '1' when op = "1000" else '0';
    sel_clm <= '1' when op(3 downto 2) = "10" and op(1 downto 0) /= "00" else '0';
 
    -- signs (RISC-V order for 0001/0010/0011: mulh, mulhsu, mulhu)
    with op select a_sign <=
        a(WIDTH-1) when "0001" | "0010" | "0101",
        '0'        when others;
    with op select b_sign <=
        b(WIDTH-1) when "0001" | "0101" | "0111",
        '0'        when others;
    with op select c_sign <=
        c(WIDTH-1) when "0101" | "0111",
        '0'        when others;
 
    c_mul <= c when op(3 downto 2) = "01" else ALLZERO;   -- only fma adds c
 
    -- clmul unit
    clmulu : entity work.clmul32
        port map(clk => clk, en => en, a => a, b => b, clmull=>clmull_r,
        clmulh=>clmulh_r,clmulr=>clmulr_r);
 
    -- popcnt unit
    popcntu : entity work.popcnt32
        generic map (WIDTH => WIDTH)
        port map (a=>a, en=>en, clk=>clk,cnt=>popcnt_r);
 
    -- mul unit (fma unit: same unit, c added in the first DSP)
    mulu : entity work.mul32
        generic map (WIDTH => WIDTH)
        port map(clk=>clk, en=>en,
                 a=>a_sign & a, b=>b_sign & b, c=>c_sign & c_mul,
                 lo=>mull_r, hi=>mulh_r);
 
    -- status lines
    mtag(0) <= sel_mul & (op(1) or op(0));          -- hi for x001/x010/x011
    ptag(0) <= (0 => sel_pop);
    ctag(0) <= sel_clm & op(1 downto 0);
 
    mtag_dly : for k in 1 to LAT_MUL generate
        r : entity work.generic_register generic map (N => 2)
            port map (clk => clk, reset => '0', enable => en, data => mtag(k-1), qout => mtag(k));
    end generate;
    ptag_dly : for k in 1 to LAT_POP generate
        r : entity work.generic_register generic map (N => 1)
            port map (clk => clk, reset => '0', enable => en, data => ptag(k-1), qout => ptag(k));
    end generate;
    ctag_dly : for k in 1 to LAT_CLMUL generate
        r : entity work.generic_register generic map (N => 3)
            port map (clk => clk, reset => '0', enable => en, data => ctag(k-1), qout => ctag(k));
    end generate;
 
    -- one bus per unit; zero unless that unit is finishing an op
    with mtag(LAT_MUL) select mul_out <=
        mull_r   when "10",
        mulh_r   when "11",
        ALLZERO  when others;
    pop_out <= popcnt_r when ptag(LAT_POP)(0) = '1' else ALLZERO;
    with ctag(LAT_CLMUL) select clm_out <=
        clmull_r when "101",
        clmulr_r when "110",
        clmulh_r when "111",
        ALLZERO  when others;
 
    done_n <= mtag(LAT_MUL)(1) & ptag(LAT_POP)(0) & ctag(LAT_CLMUL)(2);
 
    -- result
    result_r <= mul_out or pop_out or clm_out;
 
    -- output registers
    done_reg : entity work.generic_register generic map (N => 3)
        port map (clk => clk, reset => '0', enable => en, data => done_n, qout => done);
    result_reg : entity work.generic_register generic map (N => WIDTH)
        port map (clk => clk, reset => '0', enable => en, data => result_r, qout => result_q);
    mul_reg : entity work.generic_register generic map (N => WIDTH)
        port map (clk => clk, reset => '0', enable => en, data => mul_out, qout => mul_res);
    pop_reg : entity work.generic_register generic map (N => WIDTH)
        port map (clk => clk, reset => '0', enable => en, data => pop_out, qout => pop_res);
    clm_reg : entity work.generic_register generic map (N => WIDTH)
        port map (clk => clk, reset => '0', enable => en, data => clm_out, qout => clm_res);
 
    result <= result_q;
 
    -- Zero flag: compare the registered result, register the answer
    zero_n(0) <= '1' when result_q = ALLZERO else '0';
    zero_reg : entity work.generic_register generic map (N => 1)
        port map (clk => clk, reset => '0', enable => en, data => zero_n, qout => zero_q);
    zero <= zero_q(0);
 
end architecture rtl;