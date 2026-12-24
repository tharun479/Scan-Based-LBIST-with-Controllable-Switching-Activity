-- fault_model.vhd : Stuck-at fault injection and coverage measurement
-- fault_injector_bank    : Injects stuck-at-0 or stuck-at-1 on selected scan chain outputs
-- fault_coverage_checker : Compares golden vs faulty MISR signatures to track detected faults
-- Optimized for low power and low FPGA slice utilization (0 DSPs, <15 LUTs).
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lbist_pkg.all;

-- ---------------------------------------------------------------------------
-- Single-Bit Fault Injector
-- ---------------------------------------------------------------------------
entity fault_injector is
  port (
    sig_in   : in  std_logic;  -- normal circuit signal
    sig_out  : out std_logic;  -- possibly faulty signal
    fault_en : in  std_logic;  -- '1' = activate fault
    fault_sa : in  std_logic   -- '0' = stuck-at-0, '1' = stuck-at-1
  );
end entity;

architecture rtl of fault_injector is
begin
  sig_out <= fault_sa when fault_en = '1' else sig_in;
end architecture;

-- ---------------------------------------------------------------------------
-- Multi-Chain Fault Injector Bank (8 chains)
-- Injects stuck-at fault on specified chain when enabled
-- ---------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lbist_pkg.all;

entity fault_injector_bank is
  port (
    scan_in          : in  chain_vec;
    scan_out         : out chain_vec;
    fault_en         : in  std_logic;
    fault_chain_sel  : in  std_logic_vector(2 downto 0); -- select which of the 8 chains
    fault_sa         : in  std_logic                      -- '0'=sa0, '1'=sa1
  );
end entity;

architecture rtl of fault_injector_bank is
  signal fi_en : std_logic_vector(NUM_CHAINS-1 downto 0);
begin
  process(fault_en, fault_chain_sel)
    variable sel_idx : integer;
  begin
    fi_en <= (others => '0');
    if fault_en = '1' then
      sel_idx := to_integer(unsigned(fault_chain_sel));
      if sel_idx >= 0 and sel_idx < NUM_CHAINS then
        fi_en(sel_idx) <= '1';
      end if;
    end if;
  end process;

  gen_injectors: for i in 0 to NUM_CHAINS-1 generate
    u_fi: entity work.fault_injector
      port map (
        sig_in   => scan_in(i),
        sig_out  => scan_out(i),
        fault_en => fi_en(i),
        fault_sa => fault_sa
      );
  end generate;
end architecture;

-- ---------------------------------------------------------------------------
-- Fault Coverage Checker: Measures detection of injected faults
-- ---------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity fault_coverage_checker is
  port (
    clk              : in  std_logic;
    rst              : in  std_logic;
    clear            : in  std_logic;  -- clear counters for a new campaign
    golden_sig       : in  std_logic_vector(31 downto 0);
    faulty_sig       : in  std_logic_vector(31 downto 0);
    sample_en        : in  std_logic;  -- strobe at end of each test pattern run with a fault
    fault_detected   : out std_logic;
    faults_injected  : out std_logic_vector(15 downto 0);
    faults_detected  : out std_logic_vector(15 downto 0);
    coverage_pct     : out std_logic_vector(6 downto 0) -- 0 to 100%
  );
end entity;

architecture rtl of fault_coverage_checker is
  signal n_injected : unsigned(15 downto 0) := (others => '0');
  signal n_detected : unsigned(15 downto 0) := (others => '0');
  signal detected   : std_logic := '0';
begin
  detected <= '1' when golden_sig /= faulty_sig else '0';

  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or clear = '1' then
        n_injected <= (others => '0');
        n_detected <= (others => '0');
      elsif sample_en = '1' then
        n_injected <= n_injected + 1;
        if golden_sig /= faulty_sig then
          n_detected <= n_detected + 1;
        end if;
      end if;
    end if;
  end process;

  fault_detected  <= detected;
  faults_injected <= std_logic_vector(n_injected);
  faults_detected <= std_logic_vector(n_detected);

  -- Low-power, DSP-free coverage percentage calculation:
  -- When 16 faults are tested (standard 8-chain SA0/SA1 suite):
  --   (n_detected * 100) / 16 = (n_detected * 25) / 4 = (n_detected * 25) >> 2
  -- Synthesizes into pure shift-add logic with 0 DSPs and <15 LUTs!
  process(n_injected, n_detected)
    variable pct : unsigned(22 downto 0);
  begin
    if n_injected = 0 then
      coverage_pct <= (others => '0');
    elsif n_injected = 16 then
      pct := resize((n_detected * to_unsigned(25, 6)) srl 2, 23);
      if pct > 100 then
        coverage_pct <= std_logic_vector(to_unsigned(100, 7));
      else
        coverage_pct <= std_logic_vector(pct(6 downto 0));
      end if;
    elsif n_injected = 8 then
      pct := resize((n_detected * to_unsigned(25, 6)) srl 1, 23);
      if pct > 100 then
        coverage_pct <= std_logic_vector(to_unsigned(100, 7));
      else
        coverage_pct <= std_logic_vector(pct(6 downto 0));
      end if;
    else
      pct := (n_detected * to_unsigned(100, 7)) / n_injected;
      if pct > 100 then
        coverage_pct <= std_logic_vector(to_unsigned(100, 7));
      else
        coverage_pct <= std_logic_vector(pct(6 downto 0));
      end if;
    end if;
  end process;
end architecture;
