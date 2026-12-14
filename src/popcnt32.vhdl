-- Pipelined Population Count
-- Engineer: Christopher J. Cole
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use ieee.math_real.all;

-- Basically, we use a tree of adders (3:2 compressors)
entity popcnt32 is
    generic (WIDTH : positive := 32);
    port (
        a : in std_logic_vector(WIDTH-1 downto 0);
        en: in std_logic;
        clk: in std_logic;
        cnt: out std_logic_vector(WIDTH-1 downto 0)
    );
end entity popcnt32;

architecture rtl of popcnt32 is
    -- 64-entry lookup tables, one entry per 6-bit input pattern
    type table_t is array (0 to 63) of std_logic_vector(3 downto 0);
 
    -- stage1: number of ones in 6 bits (0..6)
    function mk_pop6 return table_t is
        variable t : table_t;
        variable c : natural;
    begin
        for i in 0 to 63 loop
            c := 0;
            for b in 0 to 5 loop
                if (i / 2**b) mod 2 = 1 then c := c + 1; end if;
            end loop;
            t(i) := std_logic_vector(to_unsigned(c, 4));
        end loop;
        return t;
    end function;
 
    -- stage2: index = hi(2..0) & lo(2..0), entry = hi + lo (0..14)
    function mk_add33 return table_t is
        variable t : table_t;
    begin
        for i in 0 to 63 loop
            t(i) := std_logic_vector(to_unsigned((i / 8) + (i mod 8), 4));
        end loop;
        return t;
    end function;
 
    -- stage3: index = col1(2..0) & col0(2..0),
    --     entry = ones(col0) + 2*ones(col1) (0..9)
    function mk_gpc33 return table_t is
        variable t : table_t;
        variable c0, c1 : natural;
    begin
        for i in 0 to 63 loop
            c0 := 0; c1 := 0;
            for b in 0 to 2 loop
                if (i / 2**b)     mod 2 = 1 then c0 := c0 + 1; end if;
                if (i / 2**(b+3)) mod 2 = 1 then c1 := c1 + 1; end if;
            end loop;
            t(i) := std_logic_vector(to_unsigned(c0 + 2*c1, 4));
        end loop;
        return t;
    end function;
 
    -- stage4: index = q(3..0) & p(3..2), entry = q + p(3..2) (only 0..11 reachable)
    function mk_add42 return table_t is
        variable t : table_t;
    begin
        for i in 0 to 63 loop
            t(i) := std_logic_vector(to_unsigned(((i / 4) + (i mod 4)) mod 16, 4));
        end loop;
        return t;
    end function;
 
    constant POP6  : table_t := mk_pop6;
    constant ADD33 : table_t := mk_add33;
    constant GPC33 : table_t := mk_gpc33;
    constant ADD42 : table_t := mk_add42;
 
    type cnt3_t is array (0 to 5) of std_logic_vector(2 downto 0);
    type sum4_t is array (0 to 2) of std_logic_vector(3 downto 0);
    type idx6_t is array (0 to 2) of std_logic_vector(5 downto 0);
 
    signal apad      : std_logic_vector(35 downto 0);
    signal c1, r1    : cnt3_t; -- S1 out / reg
    signal pair      : idx6_t; -- S2 inputs
    signal c2, r2    : sum4_t; -- S2 out / reg
    signal col01     : std_logic_vector(5 downto 0); -- S3 inputs
    signal col23     : std_logic_vector(5 downto 0);
    signal p_n, q_n  : std_logic_vector(3 downto 0); -- S3 out
    signal p_r, q_r  : std_logic_vector(3 downto 0); -- S3 reg
    signal s4in      : std_logic_vector(5 downto 0); -- S4 input
    signal hi_n      : std_logic_vector(3 downto 0); -- S4 upper bits
    signal res_n     : std_logic_vector(5 downto 0); -- S4 out
    signal res_r     : std_logic_vector(5 downto 0); -- S4 reg
begin 
    -- zero-pad input to 36 bits
    apad(WIDTH-1 downto 0) <= a;
    pad : if WIDTH < 36 generate
        apad(35 downto WIDTH) <= (others => '0');
    end generate;
 
    -- S1: six 6:3 counters
    s1 : for i in 0 to 5 generate
        c1(i) <= POP6(to_integer(unsigned(apad(6*i+5 downto 6*i))))(2 downto 0);
        reg : entity work.generic_register
            generic map (N => 3)
            port map (clk => clk, reset => '0', enable => en,
                      data => c1(i), qout => r1(i));
    end generate;
 
    -- S2: three 3b+3b adders
    s2 : for k in 0 to 2 generate
        pair(k) <= r1(2*k+1) & r1(2*k);
        c2(k)   <= ADD33(to_integer(unsigned(pair(k))));
        reg : entity work.generic_register
            generic map (N => 4)
            port map (clk => clk, reset => '0', enable => en,
                      data => c2(k), qout => r2(k));
    end generate;
 
    -- S3: count bit columns 0,1 into P (weight 1) and columns 2,3 into Q (weight 4)
    col01 <= r2(2)(1) & r2(1)(1) & r2(0)(1) & r2(2)(0) & r2(1)(0) & r2(0)(0);
    col23 <= r2(2)(3) & r2(1)(3) & r2(0)(3) & r2(2)(2) & r2(1)(2) & r2(0)(2);
    p_n   <= GPC33(to_integer(unsigned(col01)));
    q_n   <= GPC33(to_integer(unsigned(col23)));
 
    p_reg : entity work.generic_register
        generic map (N => 4)
        port map (clk => clk, reset => '0', enable => en,
                  data => p_n, qout => p_r);
    q_reg : entity work.generic_register
        generic map (N => 4)
        port map (clk => clk, reset => '0', enable => en,
                  data => q_n, qout => q_r);
 
    -- S4: count = P + 4*Q. Bits 1..0 are P's, bits 5..2 = Q + P(3..2)
    s4in  <= q_r & p_r(3 downto 2);
    hi_n  <= ADD42(to_integer(unsigned(s4in)));
    res_n <= hi_n & p_r(1 downto 0);
 
    res_reg : entity work.generic_register
        generic map (N => 6)
        port map (clk => clk, reset => '0', enable => en,
                  data => res_n, qout => res_r);
 
    cnt <= std_logic_vector(resize(unsigned(res_r), WIDTH));
 
end architecture rtl;