-- mips32_regfile.vhd  (corrected)
-- MIPS32 32x32-bit register file with proper LBIST scan interface.
-- Scan organisation: 4 chains x 160 bits (5 regs x 32 bits per chain).
--   Chain 0 : regs  0- 4   ($zero,$at,$v0,$v1,$a0)
--   Chain 1 : regs  5- 9   ($a1,$a2,$a3,$t0,$t1)
--   Chain 2 : regs 10-14   ($t2,$t3,$t4,$t5,$t6)
--   Chain 3 : regs 15-19   ($t7,$s0,$s1,$s2,$s3)
-- Regs 20-31 are written/read normally but are not in the scan path.
-- first_cell(c) = current bit-0 of chain c BEFORE the next shift_en pulse.
-- This is the value toggle_ctrl needs for hold-or-load decisions.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_regfile is
  port (
    clk        : in  std_logic;
    rst        : in  std_logic;
    -- Normal datapath ports
    we         : in  std_logic;
    raddr1     : in  std_logic_vector(4 downto 0);
    raddr2     : in  std_logic_vector(4 downto 0);
    waddr      : in  std_logic_vector(4 downto 0);
    wdata      : in  std_logic_vector(31 downto 0);
    rdata1     : out std_logic_vector(31 downto 0);
    rdata2     : out std_logic_vector(31 downto 0);
    -- LBIST scan ports (4 chains x 160 bits)
    shift_en   : in  std_logic;
    capture_en : in  std_logic;
    scan_in    : in  std_logic_vector(3 downto 0);  -- 1 bit per chain
    scan_out   : out std_logic_vector(3 downto 0);  -- MSB of each chain
    first_cell : out std_logic_vector(3 downto 0)   -- bit-0 of each chain
  );
end entity;

architecture rtl of mips32_regfile is
  type reg_array_t  is array (0 to 31) of std_logic_vector(31 downto 0);
  -- Four 160-bit scan shift registers; each holds 5 x 32-bit registers.
  -- Bit 159 is MSB (exits first as scan_out).
  -- Bit   0 is LSB (most recently entered; exposed as first_cell).
  type scan_chain_t is array (0 to 3)  of std_logic_vector(159 downto 0);

  signal regs     : reg_array_t  := (others => (others => '0'));
  signal sc       : scan_chain_t := (others => (others => '0'));
begin
  -- -------------------------------------------------------------------------
  -- Clocked: scan shift, capture, or normal write
  -- -------------------------------------------------------------------------
  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        regs <= (others => (others => '0'));
        sc   <= (others => (others => '0'));
      elsif shift_en = '1' then
        -- Serial scan shift: scan_in enters at bit 0; MSB (159) exits
        for c in 0 to 3 loop
          sc(c) <= sc(c)(158 downto 0) & scan_in(c);
        end loop;
      elsif capture_en = '1' then
        -- Parallel capture: load five registers per chain into the shift register.
        -- reg[c*5] loaded into bits [31:0], reg[c*5+1] into [63:32], ...,
        -- reg[c*5+4] into [159:128].  After capture the highest-index register
        -- will be the first to emerge on scan_out.
        for c in 0 to 3 loop
          for r in 0 to 4 loop
            sc(c)(r*32+31 downto r*32) <= regs(c*5 + r);
          end loop;
        end loop;
      elsif we = '1' and unsigned(waddr) /= 0 then
        regs(to_integer(unsigned(waddr))) <= wdata;
      end if;
    end if;
  end process;

  -- -------------------------------------------------------------------------
  -- Combinational: asynchronous register file reads ($0 always 0)
  -- -------------------------------------------------------------------------
  rdata1 <= (others => '0') when raddr1 = "00000"
            else regs(to_integer(unsigned(raddr1)));
  rdata2 <= (others => '0') when raddr2 = "00000"
            else regs(to_integer(unsigned(raddr2)));

  -- -------------------------------------------------------------------------
  -- Scan chain outputs (combinational; read current register value)
  -- -------------------------------------------------------------------------
  gen_sc_io: for c in 0 to 3 generate
    scan_out(c)   <= sc(c)(159);  -- MSB of shift register
    first_cell(c) <= sc(c)(0);   -- bit-0 = most-recently-entered; pre-shift value
  end generate;
end architecture;
