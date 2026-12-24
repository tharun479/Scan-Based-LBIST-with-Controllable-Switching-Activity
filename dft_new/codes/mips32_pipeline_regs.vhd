-- mips32_pipeline_regs.vhd  (corrected)
-- All four MIPS32 pipeline registers in one entity.
-- Each stage has a 160-bit scan chain; first_cell(c) exposes bit-0 of chain c.
--
-- Scan sizes (all exactly 160 bits):
--   Chain 0  IF/ID  : pc4(32) + instr(32) + padding(96)          = 160
--   Chain 1  ID/EX  : pc4+rd1+rd2+imm(128) + rs+rt+rd+sh(20)
--                     + ctrl_12b(12)                              = 160
--   Chain 2  EX/MEM : pcb+alu+wdata(96) + zero(1) + rd(5)
--                     + ctrl_5b(5) + padding(53)                  = 160
--   Chain 3  MEM/WB : rdata+alu(64) + rd(5) + ctrl_2b(2)
--                     + padding(89)                               = 160
--
-- ID/EX control bus layout (12 bits) – used by datapath:
--   [11]=reg_dst  [10]=alu_src  [9]=mem_to_reg  [8]=reg_write
--   [7]=mem_read  [6]=mem_write [5]=branch      [4]=branch_ne
--   [3:0]=alu_ctrl[3:0]
--
-- EX/MEM control bus layout (5 bits):
--   [4]=mem_to_reg  [3]=reg_write  [2]=mem_read
--   [1]=mem_write   [0]=branch_taken
--
-- MEM/WB control bus layout (2 bits):
--   [1]=mem_to_reg  [0]=reg_write
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_pipeline_regs is
  port (
    clk   : in  std_logic;
    rst   : in  std_logic;
    stall : in  std_logic;
    -- -----------------------------------------------------------------------
    -- IF/ID stage register
    -- -----------------------------------------------------------------------
    flush_id       : in  std_logic;
    ifid_in_pc4    : in  std_logic_vector(31 downto 0);
    ifid_in_instr  : in  std_logic_vector(31 downto 0);
    ifid_out_pc4   : out std_logic_vector(31 downto 0);
    ifid_out_instr : out std_logic_vector(31 downto 0);
    -- -----------------------------------------------------------------------
    -- ID/EX stage register
    -- -----------------------------------------------------------------------
    flush_ex       : in  std_logic;
    idex_in_pc4    : in  std_logic_vector(31 downto 0);
    idex_in_rd1    : in  std_logic_vector(31 downto 0);
    idex_in_rd2    : in  std_logic_vector(31 downto 0);
    idex_in_imm    : in  std_logic_vector(31 downto 0);
    idex_in_rs     : in  std_logic_vector(4 downto 0);
    idex_in_rt     : in  std_logic_vector(4 downto 0);
    idex_in_rd     : in  std_logic_vector(4 downto 0);
    idex_in_shamt  : in  std_logic_vector(4 downto 0);
    idex_in_ctrl   : in  std_logic_vector(11 downto 0);  -- 12-bit ctrl bus
    idex_out_pc4   : out std_logic_vector(31 downto 0);
    idex_out_rd1   : out std_logic_vector(31 downto 0);
    idex_out_rd2   : out std_logic_vector(31 downto 0);
    idex_out_imm   : out std_logic_vector(31 downto 0);
    idex_out_rs    : out std_logic_vector(4 downto 0);
    idex_out_rt    : out std_logic_vector(4 downto 0);
    idex_out_rd    : out std_logic_vector(4 downto 0);
    idex_out_shamt : out std_logic_vector(4 downto 0);
    idex_out_ctrl  : out std_logic_vector(11 downto 0);
    -- -----------------------------------------------------------------------
    -- EX/MEM stage register
    -- -----------------------------------------------------------------------
    exmem_in_pc_branch  : in  std_logic_vector(31 downto 0);
    exmem_in_alu_result : in  std_logic_vector(31 downto 0);
    exmem_in_zero       : in  std_logic;
    exmem_in_wdata      : in  std_logic_vector(31 downto 0);
    exmem_in_rd         : in  std_logic_vector(4 downto 0);
    exmem_in_ctrl       : in  std_logic_vector(4 downto 0);  -- 5-bit ctrl bus
    exmem_out_pc_branch : out std_logic_vector(31 downto 0);
    exmem_out_alu_result: out std_logic_vector(31 downto 0);
    exmem_out_zero      : out std_logic;
    exmem_out_wdata     : out std_logic_vector(31 downto 0);
    exmem_out_rd        : out std_logic_vector(4 downto 0);
    exmem_out_ctrl      : out std_logic_vector(4 downto 0);
    -- -----------------------------------------------------------------------
    -- MEM/WB stage register
    -- -----------------------------------------------------------------------
    memwb_in_rdata  : in  std_logic_vector(31 downto 0);
    memwb_in_alu    : in  std_logic_vector(31 downto 0);
    memwb_in_rd     : in  std_logic_vector(4 downto 0);
    memwb_in_ctrl   : in  std_logic_vector(1 downto 0);  -- 2-bit ctrl bus
    memwb_out_rdata : out std_logic_vector(31 downto 0);
    memwb_out_alu   : out std_logic_vector(31 downto 0);
    memwb_out_rd    : out std_logic_vector(4 downto 0);
    memwb_out_ctrl  : out std_logic_vector(1 downto 0);
    -- -----------------------------------------------------------------------
    -- LBIST scan ports (4 chains x 160 bits)
    -- -----------------------------------------------------------------------
    shift_en   : in  std_logic;
    capture_en : in  std_logic;
    scan_in    : in  std_logic_vector(3 downto 0);
    scan_out   : out std_logic_vector(3 downto 0);
    first_cell : out std_logic_vector(3 downto 0)  -- bit-0 of each scan chain
  );
end entity;

architecture rtl of mips32_pipeline_regs is
  -- Pipeline register storage
  signal ifid_pc4   : std_logic_vector(31 downto 0) := (others => '0');
  signal ifid_instr : std_logic_vector(31 downto 0) := (others => '0');

  signal idex_pc4   : std_logic_vector(31 downto 0) := (others => '0');
  signal idex_rd1   : std_logic_vector(31 downto 0) := (others => '0');
  signal idex_rd2   : std_logic_vector(31 downto 0) := (others => '0');
  signal idex_imm   : std_logic_vector(31 downto 0) := (others => '0');
  signal idex_rs    : std_logic_vector(4  downto 0) := (others => '0');
  signal idex_rt    : std_logic_vector(4  downto 0) := (others => '0');
  signal idex_rd    : std_logic_vector(4  downto 0) := (others => '0');
  signal idex_shamt : std_logic_vector(4  downto 0) := (others => '0');
  signal idex_ctrl  : std_logic_vector(11 downto 0) := (others => '0');

  signal exmem_pcb  : std_logic_vector(31 downto 0) := (others => '0');
  signal exmem_alu  : std_logic_vector(31 downto 0) := (others => '0');
  signal exmem_zero : std_logic := '0';
  signal exmem_wdat : std_logic_vector(31 downto 0) := (others => '0');
  signal exmem_rd   : std_logic_vector(4  downto 0) := (others => '0');
  signal exmem_ctrl : std_logic_vector(4  downto 0) := (others => '0');

  signal memwb_rdata: std_logic_vector(31 downto 0) := (others => '0');
  signal memwb_alu  : std_logic_vector(31 downto 0) := (others => '0');
  signal memwb_rd   : std_logic_vector(4  downto 0) := (others => '0');
  signal memwb_ctrl : std_logic_vector(1  downto 0) := (others => '0');

  -- Four 160-bit scan shift registers (one per pipeline stage)
  signal sc0 : std_logic_vector(159 downto 0) := (others => '0'); -- IF/ID
  signal sc1 : std_logic_vector(159 downto 0) := (others => '0'); -- ID/EX
  signal sc2 : std_logic_vector(159 downto 0) := (others => '0'); -- EX/MEM
  signal sc3 : std_logic_vector(159 downto 0) := (others => '0'); -- MEM/WB
begin

  -- =========================================================================
  -- IF/ID register  (scan chain 0)
  -- =========================================================================
  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or flush_id = '1' then
        ifid_pc4   <= (others => '0');
        ifid_instr <= x"00000000";  -- NOP
        sc0        <= (others => '0');
      elsif shift_en = '1' then
        sc0 <= sc0(158 downto 0) & scan_in(0);
      elsif capture_en = '1' then
        -- Bit layout [159:96]=padding [95:64]=pc4 [63:32]=instr [31:0]=padding
        sc0(159 downto 96) <= (others => '0');
        sc0(95  downto 64) <= ifid_pc4;
        sc0(63  downto 32) <= ifid_instr;
        sc0(31  downto  0) <= (others => '0');
      elsif stall = '0' then
        ifid_pc4   <= ifid_in_pc4;
        ifid_instr <= ifid_in_instr;
      end if;
    end if;
  end process;

  -- =========================================================================
  -- ID/EX register  (scan chain 1)
  -- Layout: [159:148]=ctrl(12) [147:143]=shamt [142:138]=rd [137:133]=rt
  --         [132:128]=rs [127:96]=imm [95:64]=rd2 [63:32]=rd1 [31:0]=pc4
  -- Total = 12+5+5+5+5+32+32+32+32 = 160 bits exactly.
  -- =========================================================================
  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or flush_ex = '1' then
        idex_pc4   <= (others => '0');
        idex_rd1   <= (others => '0');
        idex_rd2   <= (others => '0');
        idex_imm   <= (others => '0');
        idex_rs    <= (others => '0');
        idex_rt    <= (others => '0');
        idex_rd    <= (others => '0');
        idex_shamt <= (others => '0');
        idex_ctrl  <= (others => '0');  -- NOP: all control signals clear
        sc1        <= (others => '0');
      elsif shift_en = '1' then
        sc1 <= sc1(158 downto 0) & scan_in(1);
      elsif capture_en = '1' then
        sc1(159 downto 148) <= idex_ctrl;
        sc1(147 downto 143) <= idex_shamt;
        sc1(142 downto 138) <= idex_rd;
        sc1(137 downto 133) <= idex_rt;
        sc1(132 downto 128) <= idex_rs;
        sc1(127 downto  96) <= idex_imm;
        sc1( 95 downto  64) <= idex_rd2;
        sc1( 63 downto  32) <= idex_rd1;
        sc1( 31 downto   0) <= idex_pc4;
      elsif stall = '1' then
        -- Load-use stall: insert bubble (keep PC/data, clear ctrl = NOP)
        idex_pc4   <= idex_in_pc4;
        idex_rd1   <= idex_in_rd1;
        idex_rd2   <= idex_in_rd2;
        idex_imm   <= idex_in_imm;
        idex_rs    <= idex_in_rs;
        idex_rt    <= idex_in_rt;
        idex_rd    <= idex_in_rd;
        idex_shamt <= idex_in_shamt;
        idex_ctrl  <= (others => '0');  -- bubble: no control effects
      else
        idex_pc4   <= idex_in_pc4;
        idex_rd1   <= idex_in_rd1;
        idex_rd2   <= idex_in_rd2;
        idex_imm   <= idex_in_imm;
        idex_rs    <= idex_in_rs;
        idex_rt    <= idex_in_rt;
        idex_rd    <= idex_in_rd;
        idex_shamt <= idex_in_shamt;
        idex_ctrl  <= idex_in_ctrl;
      end if;
    end if;
  end process;

  -- =========================================================================
  -- EX/MEM register  (scan chain 2)
  -- Layout: [159:107]=padding(53) [106:102]=ctrl [101:97]=rd
  --         [96:65]=wdata [64]=zero [63:32]=alu [31:0]=pcb
  -- Total used = 53+5+5+32+1+32+32 = 160 bits.
  -- =========================================================================
  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        exmem_pcb  <= (others => '0');
        exmem_alu  <= (others => '0');
        exmem_zero <= '0';
        exmem_wdat <= (others => '0');
        exmem_rd   <= (others => '0');
        exmem_ctrl <= (others => '0');
        sc2        <= (others => '0');
      elsif shift_en = '1' then
        sc2 <= sc2(158 downto 0) & scan_in(2);
      elsif capture_en = '1' then
        sc2(159 downto 107) <= (others => '0');
        sc2(106 downto 102) <= exmem_ctrl;
        sc2(101 downto  97) <= exmem_rd;
        sc2( 96 downto  65) <= exmem_wdat;
        sc2(64)             <= exmem_zero;
        sc2( 63 downto  32) <= exmem_alu;
        sc2( 31 downto   0) <= exmem_pcb;
      else
        exmem_pcb  <= exmem_in_pc_branch;
        exmem_alu  <= exmem_in_alu_result;
        exmem_zero <= exmem_in_zero;
        exmem_wdat <= exmem_in_wdata;
        exmem_rd   <= exmem_in_rd;
        exmem_ctrl <= exmem_in_ctrl;
      end if;
    end if;
  end process;

  -- =========================================================================
  -- MEM/WB register  (scan chain 3)
  -- Layout: [159:71]=padding(89) [70:69]=ctrl [68:64]=rd
  --         [63:32]=alu [31:0]=rdata
  -- Total used = 89+2+5+32+32 = 160 bits.
  -- =========================================================================
  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        memwb_rdata <= (others => '0');
        memwb_alu   <= (others => '0');
        memwb_rd    <= (others => '0');
        memwb_ctrl  <= (others => '0');
        sc3         <= (others => '0');
      elsif shift_en = '1' then
        sc3 <= sc3(158 downto 0) & scan_in(3);
      elsif capture_en = '1' then
        sc3(159 downto 71) <= (others => '0');
        sc3( 70 downto 69) <= memwb_ctrl;
        sc3( 68 downto 64) <= memwb_rd;
        sc3( 63 downto 32) <= memwb_alu;
        sc3( 31 downto  0) <= memwb_rdata;
      else
        memwb_rdata <= memwb_in_rdata;
        memwb_alu   <= memwb_in_alu;
        memwb_rd    <= memwb_in_rd;
        memwb_ctrl  <= memwb_in_ctrl;
      end if;
    end if;
  end process;

  -- =========================================================================
  -- Pipeline register read-outs
  -- =========================================================================
  ifid_out_pc4   <= ifid_pc4;
  ifid_out_instr <= ifid_instr;

  idex_out_pc4   <= idex_pc4;
  idex_out_rd1   <= idex_rd1;
  idex_out_rd2   <= idex_rd2;
  idex_out_imm   <= idex_imm;
  idex_out_rs    <= idex_rs;
  idex_out_rt    <= idex_rt;
  idex_out_rd    <= idex_rd;
  idex_out_shamt <= idex_shamt;
  idex_out_ctrl  <= idex_ctrl;

  exmem_out_pc_branch  <= exmem_pcb;
  exmem_out_alu_result <= exmem_alu;
  exmem_out_zero       <= exmem_zero;
  exmem_out_wdata      <= exmem_wdat;
  exmem_out_rd         <= exmem_rd;
  exmem_out_ctrl       <= exmem_ctrl;

  memwb_out_rdata <= memwb_rdata;
  memwb_out_alu   <= memwb_alu;
  memwb_out_rd    <= memwb_rd;
  memwb_out_ctrl  <= memwb_ctrl;

  -- =========================================================================
  -- Scan chain I/O
  -- =========================================================================
  scan_out(0) <= sc0(159);  first_cell(0) <= sc0(0);
  scan_out(1) <= sc1(159);  first_cell(1) <= sc1(0);
  scan_out(2) <= sc2(159);  first_cell(2) <= sc2(0);
  scan_out(3) <= sc3(159);  first_cell(3) <= sc3(0);
end architecture;
