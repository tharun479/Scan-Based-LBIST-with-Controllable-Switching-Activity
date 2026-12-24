-------------------------------------------------------------------------------
-- lbist_pkg.vhd : common constants / helper functions for the low-power LBIST
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package lbist_pkg is
  -- Number of parallel scan chains (phase-shifter outputs / MISR inputs)
  constant NUM_CHAINS : natural := 8;
  -- Toggle threshold width: thr = 0..256 (needs 9 bits)
  constant THR_W      : natural := 9;
  -- Number of selection-LFSR steps per shift clock (decorrelates chains)
  constant SEL_STEPS  : natural := 13;

  subtype chain_vec is std_logic_vector(NUM_CHAINS-1 downto 0);

  constant PRPG_SEED : std_logic_vector(31 downto 0) := x"ACE12468";
  constant SEL_SEED  : std_logic_vector(63 downto 0) := x"DEADBEEF0BADF00D";

  -- x^32 + x^22 + x^2 + x + 1 (maximal length), Fibonacci form, one step
  function lfsr32_step(s : std_logic_vector(31 downto 0))
    return std_logic_vector;
  -- x^64 + x^63 + x^61 + x^60 + 1 (maximal length), n steps in one call
  function lfsr64_step_n(s : std_logic_vector(63 downto 0); n : natural)
    return std_logic_vector;
  -- Phase shifter: XOR of 3 distinct LFSR taps for stream i
  function ps_bit(s : std_logic_vector(31 downto 0); i : natural)
    return std_logic;
  function popcount(v : std_logic_vector) return natural;
end package;

package body lbist_pkg is
  function lfsr32_step(s : std_logic_vector(31 downto 0))
    return std_logic_vector is
    variable fb : std_logic;
  begin
    fb := s(31) xor s(21) xor s(1) xor s(0);
    return s(30 downto 0) & fb;
  end function;

  function lfsr64_step_n(s : std_logic_vector(63 downto 0); n : natural)
    return std_logic_vector is
    variable v  : std_logic_vector(63 downto 0) := s;
    variable fb : std_logic;
  begin
    for k in 1 to n loop
      fb := v(63) xor v(62) xor v(60) xor v(59);
      v  := v(62 downto 0) & fb;
    end loop;
    return v;
  end function;

  function ps_bit(s : std_logic_vector(31 downto 0); i : natural)
    return std_logic is
  begin
    return s((5*i+1) mod 32) xor s((7*i+11) mod 32) xor s((3*i+22) mod 32);
  end function;

  function popcount(v : std_logic_vector) return natural is
    variable c : natural := 0;
  begin
    for k in v'range loop
      if v(k) = '1' then c := c + 1; end if;
    end loop;
    return c;
  end function;
end package body;
