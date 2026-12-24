-- mips32_hazard.vhd : Hazard detection unit and forwarding unit
-- Detects load-use data hazards and generates stall signals.
-- Forwarding: MEM-to-EX and WB-to-EX forwarding paths.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_hazard is
  port (
    -- Hazard detection inputs
    idex_mem_read : in  std_logic;
    idex_rt       : in  std_logic_vector(4 downto 0);
    ifid_rs       : in  std_logic_vector(4 downto 0);
    ifid_rt       : in  std_logic_vector(4 downto 0);
    -- Stall output
    stall         : out std_logic;
    -- Forwarding inputs
    exmem_reg_write : in  std_logic;
    exmem_rd        : in  std_logic_vector(4 downto 0);
    memwb_reg_write : in  std_logic;
    memwb_rd        : in  std_logic_vector(4 downto 0);
    idex_rs         : in  std_logic_vector(4 downto 0);
    idex_rt_fwd     : in  std_logic_vector(4 downto 0);
    -- Forwarding outputs: 00=register, 01=MEM/WB, 10=EX/MEM
    forward_a       : out std_logic_vector(1 downto 0);
    forward_b       : out std_logic_vector(1 downto 0)
  );
end entity;

architecture rtl of mips32_hazard is
begin
  -- Hazard detection: stall one cycle for load-use hazard
  process(idex_mem_read, idex_rt, ifid_rs, ifid_rt)
  begin
    if (idex_mem_read = '1') and
       ((idex_rt = ifid_rs) or (idex_rt = ifid_rt)) then
      stall <= '1';
    else
      stall <= '0';
    end if;
  end process;

  -- Forwarding unit: EX/MEM forwarding takes priority over MEM/WB
  process(exmem_reg_write, exmem_rd, memwb_reg_write, memwb_rd, idex_rs, idex_rt_fwd)
  begin
    -- Forward A (first ALU operand)
    if (exmem_reg_write = '1') and (exmem_rd /= "00000") and (exmem_rd = idex_rs) then
      forward_a <= "10";  -- EX/MEM forwarding
    elsif (memwb_reg_write = '1') and (memwb_rd /= "00000") and (memwb_rd = idex_rs) then
      forward_a <= "01";  -- MEM/WB forwarding
    else
      forward_a <= "00";  -- no forwarding, use register file
    end if;

    -- Forward B (second ALU operand)
    if (exmem_reg_write = '1') and (exmem_rd /= "00000") and (exmem_rd = idex_rt_fwd) then
      forward_b <= "10";  -- EX/MEM forwarding
    elsif (memwb_reg_write = '1') and (memwb_rd /= "00000") and (memwb_rd = idex_rt_fwd) then
      forward_b <= "01";  -- MEM/WB forwarding
    else
      forward_b <= "00";  -- no forwarding, use register file
    end if;
  end process;
end architecture;

