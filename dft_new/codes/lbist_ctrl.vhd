-------------------------------------------------------------------------------
-- lbist_ctrl.vhd : LBIST sequencer.
--   IDLE -> (SHIFT L cycles -> CAPTURE 1 cycle) x N -> final SHIFT (unload)
--   -> DONE.  Test time = (N+1)*L + N clocks, independent of toggle rate.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity lbist_ctrl is
  generic (CHAIN_LEN : positive := 160);
  port (
    clk          : in  std_logic;
    rst          : in  std_logic;
    start        : in  std_logic;   -- 1-clock pulse (also re-seeds generators)
    num_patterns : in  std_logic_vector(15 downto 0);  -- >= 1
    shift_en     : out std_logic;
    capture_en   : out std_logic;
    busy         : out std_logic;
    done         : out std_logic
  );
end entity;

architecture rtl of lbist_ctrl is
  type state_t is (S_IDLE, S_SHIFT, S_CAPTURE, S_DONE);
  signal state     : state_t := S_IDLE;
  signal shift_cnt : natural range 0 to CHAIN_LEN-1 := 0;
  signal pat_cnt   : unsigned(15 downto 0) := (others => '0');
  signal final     : std_logic := '0';
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        state <= S_IDLE; shift_cnt <= 0; pat_cnt <= (others => '0');
        final <= '0';
      else
        case state is
          when S_IDLE | S_DONE =>
            if start = '1' then
              state <= S_SHIFT; shift_cnt <= 0;
              pat_cnt <= (others => '0'); final <= '0';
            end if;
          when S_SHIFT =>
            if shift_cnt = CHAIN_LEN-1 then
              shift_cnt <= 0;
              if final = '1' then state <= S_DONE; else state <= S_CAPTURE; end if;
            else
              shift_cnt <= shift_cnt + 1;
            end if;
          when S_CAPTURE =>
            pat_cnt <= pat_cnt + 1;
            if pat_cnt + 1 = unsigned(num_patterns) then final <= '1'; end if;
            state <= S_SHIFT;
        end case;
      end if;
    end if;
  end process;

  shift_en   <= '1' when state = S_SHIFT   else '0';
  capture_en <= '1' when state = S_CAPTURE else '0';
  busy       <= '1' when state = S_SHIFT or state = S_CAPTURE else '0';
  done       <= '1' when state = S_DONE    else '0';
end architecture;
