-- mips32_datapath.vhd : Complete MIPS32 5-stage pipeline datapath
-- Low-power enhancements:
--   - Scan-shift blocking logic: Gates ALU inputs during scan-shift (shift_en = '1')
--     to prevent useless dynamic switching in the 32-bit ALU logic across 160 shift cycles.
--   - Decoded control bus routing, full branch resolution (BEQ + BNE).
--   - 8 scan chains x 160 bits (1,280 scan cells).
--   - True first_cell feedback exposed.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_datapath is
  port (
    clk        : in  std_logic;
    rst        : in  std_logic;
    -- Instruction memory
    imem_addr  : out std_logic_vector(31 downto 0);
    imem_data  : in  std_logic_vector(31 downto 0);
    -- Data memory
    dmem_addr  : out std_logic_vector(31 downto 0);
    dmem_wdata : out std_logic_vector(31 downto 0);
    dmem_rdata : in  std_logic_vector(31 downto 0);
    dmem_we    : out std_logic;
    dmem_re    : out std_logic;
    -- LBIST interface
    lbist_mode : in  std_logic;   -- '1' in LBIST; disables writes to memory/RF
    shift_en   : in  std_logic;
    capture_en : in  std_logic;
    scan_in    : in  std_logic_vector(7 downto 0);  -- 8 chains
    scan_out   : out std_logic_vector(7 downto 0);
    first_cell : out std_logic_vector(7 downto 0)   -- cell-0 of each chain
  );
end entity;

architecture rtl of mips32_datapath is

  -- PC
  signal pc      : std_logic_vector(31 downto 0) := (others => '0');
  signal pc4     : std_logic_vector(31 downto 0);
  signal pc_next : std_logic_vector(31 downto 0);

  -- IF stage
  signal if_instr : std_logic_vector(31 downto 0);

  -- IF/ID outputs
  signal ifid_pc4   : std_logic_vector(31 downto 0);
  signal ifid_instr : std_logic_vector(31 downto 0);

  -- ID stage decode
  signal id_opcode  : std_logic_vector(5 downto 0);
  signal id_funct   : std_logic_vector(5 downto 0);
  signal id_rs      : std_logic_vector(4 downto 0);
  signal id_rt      : std_logic_vector(4 downto 0);
  signal id_rd      : std_logic_vector(4 downto 0);
  signal id_shamt   : std_logic_vector(4 downto 0);
  signal id_imm16   : std_logic_vector(15 downto 0);
  signal id_sext    : std_logic_vector(31 downto 0);  -- sign-extended immediate
  signal id_rdata1  : std_logic_vector(31 downto 0);
  signal id_rdata2  : std_logic_vector(31 downto 0);
  -- Control unit outputs
  signal ctrl_reg_dst   : std_logic;
  signal ctrl_alu_src   : std_logic;
  signal ctrl_mem_to_reg: std_logic;
  signal ctrl_reg_write : std_logic;
  signal ctrl_mem_read  : std_logic;
  signal ctrl_mem_write : std_logic;
  signal ctrl_branch    : std_logic;
  signal ctrl_branch_ne : std_logic;
  signal ctrl_jump      : std_logic;
  signal ctrl_jal       : std_logic;
  signal ctrl_alu_op    : std_logic_vector(2 downto 0);
  signal ctrl_alu_ctrl  : std_logic_vector(3 downto 0);
  signal id_ctrl_bus    : std_logic_vector(11 downto 0);  -- 12-bit ctrl bus

  -- ID/EX outputs
  signal idex_pc4   : std_logic_vector(31 downto 0);
  signal idex_rd1   : std_logic_vector(31 downto 0);
  signal idex_rd2   : std_logic_vector(31 downto 0);
  signal idex_imm   : std_logic_vector(31 downto 0);
  signal idex_rs    : std_logic_vector(4 downto 0);
  signal idex_rt    : std_logic_vector(4 downto 0);
  signal idex_rd    : std_logic_vector(4 downto 0);
  signal idex_shamt : std_logic_vector(4 downto 0);
  signal idex_ctrl  : std_logic_vector(11 downto 0);

  -- EX stage
  signal ex_fwd_a        : std_logic_vector(1 downto 0);
  signal ex_fwd_b        : std_logic_vector(1 downto 0);
  signal ex_alu_in_a     : std_logic_vector(31 downto 0);
  signal ex_alu_in_b_r   : std_logic_vector(31 downto 0);  -- post-forwarding, pre-src-mux
  signal ex_alu_in_b     : std_logic_vector(31 downto 0);  -- post-src-mux
  signal ex_alu_a_gated  : std_logic_vector(31 downto 0);  -- scan-shift gated
  signal ex_alu_b_gated  : std_logic_vector(31 downto 0);  -- scan-shift gated
  signal ex_alu_result   : std_logic_vector(31 downto 0);
  signal ex_zero         : std_logic;
  signal ex_rd_sel       : std_logic_vector(4 downto 0);
  signal ex_pc_branch    : std_logic_vector(31 downto 0);
  signal ex_branch_taken : std_logic;
  signal ex_exmem_ctrl   : std_logic_vector(4 downto 0);

  -- EX/MEM outputs
  signal exmem_pcb   : std_logic_vector(31 downto 0);
  signal exmem_alu   : std_logic_vector(31 downto 0);
  signal exmem_zero  : std_logic;
  signal exmem_wdat  : std_logic_vector(31 downto 0);
  signal exmem_rd    : std_logic_vector(4 downto 0);
  signal exmem_ctrl  : std_logic_vector(4 downto 0);

  -- MEM/WB outputs
  signal memwb_rdata : std_logic_vector(31 downto 0);
  signal memwb_alu   : std_logic_vector(31 downto 0);
  signal memwb_rd    : std_logic_vector(4 downto 0);
  signal memwb_ctrl  : std_logic_vector(1 downto 0);

  -- WB
  signal wb_data      : std_logic_vector(31 downto 0);
  signal wb_reg_write : std_logic;

  -- Hazard
  signal stall        : std_logic;
  signal flush_id_sig : std_logic;
  signal flush_ex_sig : std_logic;

  -- Scan I/O from sub-modules
  signal rf_scan_out    : std_logic_vector(3 downto 0);
  signal rf_first_cell  : std_logic_vector(3 downto 0);
  signal pip_scan_out   : std_logic_vector(3 downto 0);
  signal pip_first_cell : std_logic_vector(3 downto 0);

begin
  -- ===========================================================================
  -- Component instantiations
  -- ===========================================================================

  u_ctrl : entity work.mips32_control
    port map (
      opcode     => id_opcode,
      funct      => id_funct,
      reg_dst    => ctrl_reg_dst,
      alu_src    => ctrl_alu_src,
      mem_to_reg => ctrl_mem_to_reg,
      reg_write  => ctrl_reg_write,
      mem_read   => ctrl_mem_read,
      mem_write  => ctrl_mem_write,
      branch     => ctrl_branch,
      branch_ne  => ctrl_branch_ne,
      jump       => ctrl_jump,
      jal        => ctrl_jal,
      alu_op     => ctrl_alu_op,
      alu_ctrl   => ctrl_alu_ctrl
    );

  u_hazard : entity work.mips32_hazard
    port map (
      idex_mem_read   => idex_ctrl(7),    -- mem_read bit of ID/EX ctrl
      idex_rt         => idex_rt,
      ifid_rs         => id_rs,
      ifid_rt         => id_rt,
      stall           => stall,
      exmem_reg_write => exmem_ctrl(3),   -- reg_write bit of EX/MEM ctrl
      exmem_rd        => exmem_rd,
      memwb_reg_write => memwb_ctrl(0),   -- reg_write bit of MEM/WB ctrl
      memwb_rd        => memwb_rd,
      idex_rs         => idex_rs,
      idex_rt_fwd     => idex_rt,
      forward_a       => ex_fwd_a,
      forward_b       => ex_fwd_b
    );

  -- Scan-shift blocking logic (Low-Power DFT technique)
  -- While shifting test patterns into the scan chains, freeze ALU inputs to prevent
  -- dynamic switching in the 32-bit ALU logic.
  -- The ALU is unblocked during normal mode (lbist_mode = '0') and capture (capture_en = '1').
  ex_alu_a_gated <= ex_alu_in_a when (lbist_mode = '0' or capture_en = '1') else (others => '0');
  ex_alu_b_gated <= ex_alu_in_b when (lbist_mode = '0' or capture_en = '1') else (others => '0');

  u_alu : entity work.mips32_alu
    port map (
      a         => ex_alu_a_gated,
      b         => ex_alu_b_gated,
      shamt     => idex_shamt,
      alu_ctrl  => idex_ctrl(3 downto 0),
      result    => ex_alu_result,
      zero      => ex_zero,
      overflow  => open,
      carry_out => open
    );

  u_regfile : entity work.mips32_regfile
    port map (
      clk        => clk,
      rst        => rst,
      we         => wb_reg_write,
      raddr1     => id_rs,
      raddr2     => id_rt,
      waddr      => memwb_rd,
      wdata      => wb_data,
      rdata1     => id_rdata1,
      rdata2     => id_rdata2,
      shift_en   => shift_en,
      capture_en => capture_en,
      scan_in    => scan_in(3 downto 0),
      scan_out   => rf_scan_out,
      first_cell => rf_first_cell
    );

  u_pipereg : entity work.mips32_pipeline_regs
    port map (
      clk             => clk,
      rst             => rst,
      stall           => stall,
      -- IF/ID
      flush_id        => flush_id_sig,
      ifid_in_pc4     => pc4,
      ifid_in_instr   => if_instr,
      ifid_out_pc4    => ifid_pc4,
      ifid_out_instr  => ifid_instr,
      -- ID/EX
      flush_ex        => flush_ex_sig,
      idex_in_pc4     => ifid_pc4,
      idex_in_rd1     => id_rdata1,
      idex_in_rd2     => id_rdata2,
      idex_in_imm     => id_sext,
      idex_in_rs      => id_rs,
      idex_in_rt      => id_rt,
      idex_in_rd      => id_rd,
      idex_in_shamt   => id_shamt,
      idex_in_ctrl    => id_ctrl_bus,
      idex_out_pc4    => idex_pc4,
      idex_out_rd1    => idex_rd1,
      idex_out_rd2    => idex_rd2,
      idex_out_imm    => idex_imm,
      idex_out_rs     => idex_rs,
      idex_out_rt     => idex_rt,
      idex_out_rd     => idex_rd,
      idex_out_shamt  => idex_shamt,
      idex_out_ctrl   => idex_ctrl,
      -- EX/MEM
      exmem_in_pc_branch  => ex_pc_branch,
      exmem_in_alu_result => ex_alu_result,
      exmem_in_zero       => ex_zero,
      exmem_in_wdata      => idex_rd2,
      exmem_in_rd         => ex_rd_sel,
      exmem_in_ctrl       => ex_exmem_ctrl,
      exmem_out_pc_branch => exmem_pcb,
      exmem_out_alu_result=> exmem_alu,
      exmem_out_zero      => exmem_zero,
      exmem_out_wdata     => exmem_wdat,
      exmem_out_rd        => exmem_rd,
      exmem_out_ctrl      => exmem_ctrl,
      -- MEM/WB
      memwb_in_rdata  => dmem_rdata,
      memwb_in_alu    => exmem_alu,
      memwb_in_rd     => exmem_rd,
      memwb_in_ctrl   => exmem_ctrl(4 downto 3),
      memwb_out_rdata => memwb_rdata,
      memwb_out_alu   => memwb_alu,
      memwb_out_rd    => memwb_rd,
      memwb_out_ctrl  => memwb_ctrl,
      -- Scan
      shift_en        => shift_en,
      capture_en      => capture_en,
      scan_in         => scan_in(7 downto 4),
      scan_out        => pip_scan_out,
      first_cell      => pip_first_cell
    );

  -- ===========================================================================
  -- IF stage
  -- ===========================================================================
  if_instr  <= imem_data;
  imem_addr <= pc;
  pc4       <= std_logic_vector(unsigned(pc) + 4);

  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        pc <= (others => '0');
      elsif lbist_mode = '0' then
        if stall = '0' then
          pc <= pc_next;
        end if;
      end if;
    end if;
  end process;

  pc_next      <= exmem_pcb when exmem_ctrl(0) = '1' else pc4;
  flush_id_sig <= exmem_ctrl(0);
  flush_ex_sig <= exmem_ctrl(0);

  -- ===========================================================================
  -- ID stage
  -- ===========================================================================
  id_opcode <= ifid_instr(31 downto 26);
  id_rs     <= ifid_instr(25 downto 21);
  id_rt     <= ifid_instr(20 downto 16);
  id_rd     <= ifid_instr(15 downto 11);
  id_shamt  <= ifid_instr(10 downto  6);
  id_funct  <= ifid_instr( 5 downto  0);
  id_imm16  <= ifid_instr(15 downto  0);

  id_sext <= (31 downto 16 => id_imm16(15)) & id_imm16;

  id_ctrl_bus <= ctrl_reg_dst & ctrl_alu_src & ctrl_mem_to_reg & ctrl_reg_write &
                 ctrl_mem_read & ctrl_mem_write & ctrl_branch & ctrl_branch_ne &
                 ctrl_alu_ctrl;

  -- ===========================================================================
  -- EX stage
  -- ===========================================================================
  ex_alu_in_a <= exmem_alu  when ex_fwd_a = "10" else
                 wb_data    when ex_fwd_a = "01" else
                 idex_rd1;

  ex_alu_in_b_r <= exmem_alu when ex_fwd_b = "10" else
                   wb_data   when ex_fwd_b = "01" else
                   idex_rd2;

  ex_alu_in_b <= idex_imm when idex_ctrl(10) = '1' else ex_alu_in_b_r;
  ex_rd_sel   <= idex_rd when idex_ctrl(11) = '1' else idex_rt;

  ex_pc_branch <= std_logic_vector(
    unsigned(idex_pc4) + unsigned(idex_imm(29 downto 0) & "00")
  );

  ex_branch_taken <= (idex_ctrl(5) and     ex_zero) or
                     (idex_ctrl(4) and not ex_zero);

  ex_exmem_ctrl <= idex_ctrl(9) & idex_ctrl(8) & idex_ctrl(7) & idex_ctrl(6) &
                   ex_branch_taken;

  -- ===========================================================================
  -- MEM stage
  -- ===========================================================================
  dmem_addr  <= exmem_alu;
  dmem_wdata <= exmem_wdat;
  dmem_we    <= exmem_ctrl(1) and not lbist_mode;
  dmem_re    <= exmem_ctrl(2) and not lbist_mode;

  -- ===========================================================================
  -- WB stage
  -- ===========================================================================
  wb_data      <= memwb_rdata when memwb_ctrl(1) = '1' else memwb_alu;
  wb_reg_write <= memwb_ctrl(0) and not lbist_mode;

  -- ===========================================================================
  -- Scan outputs & first cell feedback
  -- ===========================================================================
  scan_out(3 downto 0)   <= rf_scan_out;
  scan_out(7 downto 4)   <= pip_scan_out;
  first_cell(3 downto 0) <= rf_first_cell;
  first_cell(7 downto 4) <= pip_first_cell;

end architecture;
