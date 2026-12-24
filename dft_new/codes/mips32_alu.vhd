-- mips32_alu.vhd : Full MIPS32 ALU supporting all R-type and I-type operations
-- Operations: ADD, ADDU, SUB, SUBU, AND, OR, XOR, NOR, SLT, SLTU, SLL, SRL, SRA, LUI
-- ALU Control: 0000=AND, 0001=OR, 0010=ADD, 0011=ADDU, 0100=SUB, 0101=SUBU,
--              0110=SLT, 0111=SLTU, 1000=SLL, 1001=SRL, 1010=SRA,
--              1011=NOR, 1100=XOR, 1101=LUI
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_alu is
  port (
    a         : in  std_logic_vector(31 downto 0);
    b         : in  std_logic_vector(31 downto 0);
    shamt     : in  std_logic_vector(4 downto 0);
    alu_ctrl  : in  std_logic_vector(3 downto 0);
    result    : out std_logic_vector(31 downto 0);
    zero      : out std_logic;
    overflow  : out std_logic;
    carry_out : out std_logic
  );
end entity;

architecture rtl of mips32_alu is
  signal res      : std_logic_vector(31 downto 0);
  signal add_res  : unsigned(32 downto 0);
  signal sub_res  : unsigned(32 downto 0);
  signal ovf      : std_logic;
  signal cout     : std_logic;
begin
  process(a, b, shamt, alu_ctrl)
    variable va   : signed(31 downto 0);
    variable vb   : signed(31 downto 0);
    variable ua   : unsigned(31 downto 0);
    variable ub   : unsigned(31 downto 0);
    variable add33: unsigned(32 downto 0);
    variable sub33: unsigned(32 downto 0);
    variable v_res: std_logic_vector(31 downto 0);
    variable v_ovf: std_logic;
    variable v_co : std_logic;
    variable sh   : integer range 0 to 31;
  begin
    va    := signed(a);
    vb    := signed(b);
    ua    := unsigned(a);
    ub    := unsigned(b);
    sh    := to_integer(unsigned(shamt));
    v_ovf := '0';
    v_co  := '0';
    v_res := (others => '0');

    case alu_ctrl is
      -- AND
      when "0000" =>
        v_res := a and b;

      -- OR
      when "0001" =>
        v_res := a or b;

      -- ADD (signed, detect overflow)
      when "0010" =>
        add33 := ('0' & ua) + ('0' & ub);
        v_res := std_logic_vector(add33(31 downto 0));
        v_co  := add33(32);
        -- signed overflow: same sign operands, different sign result
        if (a(31) = b(31)) and (v_res(31) /= a(31)) then
          v_ovf := '1';
        end if;

      -- ADDU (unsigned, no overflow trap)
      when "0011" =>
        add33 := ('0' & ua) + ('0' & ub);
        v_res := std_logic_vector(add33(31 downto 0));
        v_co  := add33(32);

      -- SUB (signed, detect overflow)
      when "0100" =>
        sub33 := ('0' & ua) - ('0' & ub);
        v_res := std_logic_vector(sub33(31 downto 0));
        v_co  := sub33(32);
        if (a(31) /= b(31)) and (v_res(31) /= a(31)) then
          v_ovf := '1';
        end if;

      -- SUBU
      when "0101" =>
        sub33 := ('0' & ua) - ('0' & ub);
        v_res := std_logic_vector(sub33(31 downto 0));
        v_co  := sub33(32);

      -- SLT (signed)
      when "0110" =>
        if va < vb then
          v_res := (0 => '1', others => '0');
        else
          v_res := (others => '0');
        end if;

      -- SLTU (unsigned)
      when "0111" =>
        if ua < ub then
          v_res := (0 => '1', others => '0');
        else
          v_res := (others => '0');
        end if;

      -- SLL (shift left logical by shamt)
      when "1000" =>
        v_res := std_logic_vector(shift_left(ua, sh));

      -- SRL (shift right logical by shamt)
      when "1001" =>
        v_res := std_logic_vector(shift_right(ua, sh));

      -- SRA (shift right arithmetic by shamt)
      when "1010" =>
        v_res := std_logic_vector(shift_right(va, sh));

      -- NOR
      when "1011" =>
        v_res := not (a or b);

      -- XOR
      when "1100" =>
        v_res := a xor b;

      -- LUI (load upper immediate: b shifted left 16)
      when "1101" =>
        v_res := b(15 downto 0) & x"0000";

      -- Default: AND
      when others =>
        v_res := a and b;
    end case;

    res      <= v_res;
    ovf      <= v_ovf;
    cout     <= v_co;
  end process;

  result    <= res;
  zero      <= '1' when res = x"00000000" else '0';
  overflow  <= ovf;
  carry_out <= cout;
end architecture;

