-- mips32_control.vhd : MIPS32 instruction decoder and control unit
-- Decodes opcode/funct and generates all pipeline control signals.
-- Supports: R-type, LW, SW, BEQ, BNE, ADDI, ADDIU, ANDI, ORI, XORI,
--           SLTI, SLTIU, LUI, J, JAL
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_control is
  port (
    opcode      : in  std_logic_vector(5 downto 0);
    funct       : in  std_logic_vector(5 downto 0);
    reg_dst     : out std_logic;             -- 1=use rd, 0=use rt as dest
    alu_src     : out std_logic;             -- 1=use sign-ext imm, 0=use rt
    mem_to_reg  : out std_logic;             -- 1=mem data to reg, 0=ALU result
    reg_write   : out std_logic;             -- 1=write to register file
    mem_read    : out std_logic;             -- 1=read data memory
    mem_write   : out std_logic;             -- 1=write data memory
    branch      : out std_logic;             -- 1=branch instruction
    branch_ne   : out std_logic;             -- 1=BNE, 0=BEQ
    jump        : out std_logic;             -- 1=jump instruction
    jal         : out std_logic;             -- 1=JAL (save return address)
    alu_op      : out std_logic_vector(2 downto 0);  -- ALU operation class
    alu_ctrl    : out std_logic_vector(3 downto 0)   -- direct ALU control
  );
end entity;

architecture rtl of mips32_control is
begin
  process(opcode, funct)
  begin
    -- Default all outputs
    reg_dst    <= '0';
    alu_src    <= '0';
    mem_to_reg <= '0';
    reg_write  <= '0';
    mem_read   <= '0';
    mem_write  <= '0';
    branch     <= '0';
    branch_ne  <= '0';
    jump       <= '0';
    jal        <= '0';
    alu_op     <= "000";
    alu_ctrl   <= "0010"; -- default ADD

    case opcode is
      -- R-type
      when "000000" =>
        reg_dst   <= '1';
        reg_write <= '1';
        alu_op    <= "010";
        -- Decode funct field for R-type ALU control
        case funct is
          when "100000" => alu_ctrl <= "0010"; -- ADD
          when "100001" => alu_ctrl <= "0011"; -- ADDU
          when "100010" => alu_ctrl <= "0100"; -- SUB
          when "100011" => alu_ctrl <= "0101"; -- SUBU
          when "100100" => alu_ctrl <= "0000"; -- AND
          when "100101" => alu_ctrl <= "0001"; -- OR
          when "100110" => alu_ctrl <= "1100"; -- XOR
          when "100111" => alu_ctrl <= "1011"; -- NOR
          when "101010" => alu_ctrl <= "0110"; -- SLT
          when "101011" => alu_ctrl <= "0111"; -- SLTU
          when "000000" => alu_ctrl <= "1000"; -- SLL
          when "000010" => alu_ctrl <= "1001"; -- SRL
          when "000011" => alu_ctrl <= "1010"; -- SRA
          when others   => alu_ctrl <= "0010";
        end case;

      -- LW
      when "100011" =>
        alu_src    <= '1';
        mem_to_reg <= '1';
        reg_write  <= '1';
        mem_read   <= '1';
        alu_op     <= "000";
        alu_ctrl   <= "0010"; -- ADD (base + offset)

      -- SW
      when "101011" =>
        alu_src   <= '1';
        mem_write <= '1';
        alu_op    <= "000";
        alu_ctrl  <= "0010"; -- ADD (base + offset)

      -- BEQ
      when "000100" =>
        branch   <= '1';
        alu_op   <= "001";
        alu_ctrl <= "0100"; -- SUB (compare)

      -- BNE
      when "000101" =>
        branch    <= '1';
        branch_ne <= '1';
        alu_op    <= "001";
        alu_ctrl  <= "0100"; -- SUB (compare)

      -- ADDI
      when "001000" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "000";
        alu_ctrl  <= "0010"; -- ADD

      -- ADDIU
      when "001001" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "000";
        alu_ctrl  <= "0011"; -- ADDU

      -- ANDI
      when "001100" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "011";
        alu_ctrl  <= "0000"; -- AND

      -- ORI
      when "001101" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "011";
        alu_ctrl  <= "0001"; -- OR

      -- XORI
      when "001110" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "011";
        alu_ctrl  <= "1100"; -- XOR

      -- SLTI
      when "001010" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "000";
        alu_ctrl  <= "0110"; -- SLT

      -- SLTIU
      when "001011" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "000";
        alu_ctrl  <= "0111"; -- SLTU

      -- LUI
      when "001111" =>
        alu_src   <= '1';
        reg_write <= '1';
        alu_op    <= "000";
        alu_ctrl  <= "1101"; -- LUI

      -- J (jump)
      when "000010" =>
        jump <= '1';

      -- JAL (jump and link)
      when "000011" =>
        jump      <= '1';
        jal       <= '1';
        reg_write <= '1';

      when others =>
        null;
    end case;
  end process;
end architecture;

