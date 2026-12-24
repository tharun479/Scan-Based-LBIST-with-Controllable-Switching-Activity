-- mips32_imem.vhd : MIPS32 instruction memory (ROM), 256 x 32-bit words
-- Pre-loaded with a comprehensive test program exercising:
--   arithmetic, logical, shifts, memory, branches, and loops.
-- Byte-addressed; word access on 4-byte boundary.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_imem is
  port (
    addr : in  std_logic_vector(31 downto 0);
    data : out std_logic_vector(31 downto 0)
  );
end entity;

architecture rtl of mips32_imem is
  type rom_t is array (0 to 255) of std_logic_vector(31 downto 0);

  -- MIPS32 machine code for test program
  -- Encoding reference:
  --   R-type: opcode(6)|rs(5)|rt(5)|rd(5)|shamt(5)|funct(6)
  --   I-type: opcode(6)|rs(5)|rt(5)|imm(16)
  --   J-type: opcode(6)|target(26)
  --
  -- Register usage:
  --   $t0=$8, $t1=$9, $t2=$10, $t3=$11, $t4=$12, $t5=$13
  --   $s0=$16, $s1=$17, $s2=$18, $zero=$0
  --
  -- Program:
  -- [00] ADDI  $t0, $zero, 0x00FF   ; t0 = 255
  -- [01] ADDI  $t1, $zero, 0x0055   ; t1 = 85
  -- [02] ADD   $t2, $t0, $t1        ; t2 = 340
  -- [03] SUB   $t3, $t0, $t1        ; t3 = 170
  -- [04] AND   $t4, $t0, $t1        ; t4 = 85
  -- [05] OR    $t5, $t0, $t1        ; t5 = 255
  -- [06] XOR   $s0, $t0, $t1        ; s0 = 170
  -- [07] NOR   $s1, $t0, $t1        ; s1 = ~255
  -- [08] SLL   $s2, $t1, 2          ; s2 = 340
  -- [09] SRL   $t2, $t0, 1          ; t2 = 127
  -- [10] SRA   $t3, $t0, 2          ; t3 = 63
  -- [11] SLT   $t4, $t1, $t0        ; t4 = 1
  -- [12] SLTU  $t5, $t1, $t0        ; t5 = 1
  -- [13] LUI   $s0, 0x1234          ; s0 = 0x12340000
  -- [14] ORI   $s0, $s0, 0x5678     ; s0 = 0x12345678
  -- [15] SW    $s0, 0($zero)        ; mem[0] = 0x12345678
  -- [16] LW    $s1, 0($zero)        ; s1 = mem[0]
  -- [17] ADDI  $t0, $zero, 0x0010   ; t0 = 16 (loop counter)
  -- [18] ADDI  $t1, $zero, 0x0001   ; t1 = 1 (increment)
  -- [19] ADDI  $s2, $zero, 0x0000   ; s2 = 0 (accumulator)
  -- [20] ADD   $s2, $s2, $t0        ; accumulate
  -- [21] SUB   $t0, $t0, $t1        ; decrement counter
  -- [22] BNE   $t0, $zero, -3       ; loop if t0 != 0 (back to [20])
  -- [23] SW    $s2, 4($zero)        ; store result
  -- [24] LW    $t4, 4($zero)        ; reload result
  -- [25] ADDI  $t0, $zero, 0x00AA   ; t0 = 0xAA
  -- [26] ADDI  $t1, $zero, 0x0055   ; t1 = 0x55
  -- [27] AND   $t2, $t0, $t1        ; t2 = 0x00
  -- [28] XORI  $t3, $t0, 0x00FF     ; t3 = 0x55
  -- [29] SLTI  $t4, $t3, 0x0100     ; t4 = 1
  -- [30] ANDI  $t5, $s0, 0x00FF     ; t5 = 0x78
  -- [31] BEQ   $t2, $zero, 2        ; skip next 2 if t2==0 (always taken)
  -- [32] ADDI  $t0, $zero, 0xDEAD   ; skipped
  -- [33] ADDI  $t1, $zero, 0xBEEF   ; skipped
  -- [34] ADDIU $t0, $zero, 0xFFFF   ; t0 = 65535 (unsigned)
  -- [35] ADDI  $t1, $zero, 0x0001   ; t1 = 1
  -- [36] ADDU  $t2, $t0, $t1        ; t2 = 65536 (no overflow trap)
  -- [37] SLL   $t3, $t2, 1          ; t3 = 131072
  -- [38] SRL   $t4, $t3, 2          ; t4 = 32768
  -- [39] SLTIU $t5, $t4, 0x8001     ; t5 = 1
  -- [40] J     0                    ; jump to address 0 (restart)
  -- [41..255] NOP (0x00000000)

  constant ROM : rom_t := (
    -- [00] ADDI $t0,$zero,0x00FF   : 001000_00000_01000_0000000011111111
    0  => x"2008_00FF",
    -- [01] ADDI $t1,$zero,0x0055   : 001000_00000_01001_0000000001010101
    1  => x"2009_0055",
    -- [02] ADD $t2,$t0,$t1         : 000000_01000_01001_01010_00000_100000
    2  => x"0109_5020",
    -- [03] SUB $t3,$t0,$t1         : 000000_01000_01001_01011_00000_100010
    3  => x"0109_5822",
    -- [04] AND $t4,$t0,$t1         : 000000_01000_01001_01100_00000_100100
    4  => x"0109_6024",
    -- [05] OR  $t5,$t0,$t1         : 000000_01000_01001_01101_00000_100101
    5  => x"0109_6825",
    -- [06] XOR $s0,$t0,$t1         : 000000_01000_01001_10000_00000_100110
    6  => x"0109_8026",
    -- [07] NOR $s1,$t0,$t1         : 000000_01000_01001_10001_00000_100111
    7  => x"0109_8827",
    -- [08] SLL $s2,$t1,2           : 000000_00000_01001_10010_00010_000000
    8  => x"0009_9080",
    -- [09] SRL $t2,$t0,1           : 000000_00000_01000_01010_00001_000010
    9  => x"0008_5042",
    -- [10] SRA $t3,$t0,2           : 000000_00000_01000_01011_00010_000011
    10 => x"0008_5883",
    -- [11] SLT $t4,$t1,$t0         : 000000_01001_01000_01100_00000_101010
    11 => x"0128_602A",
    -- [12] SLTU $t5,$t1,$t0        : 000000_01001_01000_01101_00000_101011
    12 => x"0128_682B",
    -- [13] LUI $s0,0x1234          : 001111_00000_10000_0001001000110100
    13 => x"3C10_1234",
    -- [14] ORI $s0,$s0,0x5678      : 001101_10000_10000_0101011001111000
    14 => x"3610_5678",
    -- [15] SW $s0,0($zero)         : 101011_00000_10000_0000000000000000
    15 => x"AC10_0000",
    -- [16] LW $s1,0($zero)         : 100011_00000_10001_0000000000000000
    16 => x"8C11_0000",
    -- [17] ADDI $t0,$zero,0x0010   : loop setup: counter=16
    17 => x"2008_0010",
    -- [18] ADDI $t1,$zero,0x0001
    18 => x"2009_0001",
    -- [19] ADDI $s2,$zero,0x0000
    19 => x"2012_0000",
    -- [20] ADD $s2,$s2,$t0         : accumulate
    20 => x"0248_9020",
    -- [21] SUB $t0,$t0,$t1         : decrement
    21 => x"0109_4022",
    -- [22] BNE $t0,$zero,-3        : 000101_01000_00000_1111111111111101
    --      offset = -3 in 2's complement 16-bit = 0xFFFD
    22 => x"1500_FFFD",
    -- [23] SW $s2,4($zero)
    23 => x"AC12_0004",
    -- [24] LW $t4,4($zero)
    24 => x"8C0C_0004",
    -- [25] ADDI $t0,$zero,0x00AA
    25 => x"2008_00AA",
    -- [26] ADDI $t1,$zero,0x0055
    26 => x"2009_0055",
    -- [27] AND $t2,$t0,$t1
    27 => x"0109_5024",
    -- [28] XORI $t3,$t0,0x00FF     : 001110_01000_01011_0000000011111111
    28 => x"390B_00FF",
    -- [29] SLTI $t4,$t3,0x0100     : 001010_01011_01100_0000000100000000
    29 => x"296C_0100",
    -- [30] ANDI $t5,$s0,0x00FF     : 001100_10000_01101_0000000011111111
    30 => x"320D_00FF",
    -- [31] BEQ $t2,$zero,2         : 000100_01010_00000_0000000000000010
    31 => x"114A_0002",
    -- [32] ADDI $t0,$zero,0xDEAD   (skipped if branch taken)
    32 => x"2008_DEAD",
    -- [33] ADDI $t1,$zero,0xBEEF   (skipped if branch taken)
    33 => x"2009_BEEF",
    -- [34] ADDIU $t0,$zero,0xFFFF
    34 => x"2408_FFFF",
    -- [35] ADDI $t1,$zero,0x0001
    35 => x"2009_0001",
    -- [36] ADDU $t2,$t0,$t1        : 000000_01000_01001_01010_00000_100001
    36 => x"0109_5021",
    -- [37] SLL $t3,$t2,1           : 000000_00000_01010_01011_00001_000000
    37 => x"000A_5840",
    -- [38] SRL $t4,$t3,2           : 000000_00000_01011_01100_00010_000010
    38 => x"000B_6082",
    -- [39] SLTIU $t5,$t4,0x8001    : 001011_01100_01101_1000000000000001
    39 => x"298D_8001",
    -- [40] J 0                     : 000010_00000000000000000000000000
    40 => x"0800_0000",
    -- [41..255] NOP
    others => x"0000_0000"
  );

begin
  data <= ROM(to_integer(unsigned(addr(9 downto 2))));
end architecture;

