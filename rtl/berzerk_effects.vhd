-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The sound effects: a 6840 with three timers, a noise generator, and a
-- volume of three bits for each timer.
--
-- i_addr and i_data are a write of the program to ports 40 to 47:
--   0  control of timer 1 or 3, as bit 0 of timer 2's control says
--   1  control of timer 2
--   2  upper byte for the next timer that is set
--   3, 5, 7  lower byte, which sets timer 1, 2 or 3
--   6  bits 7 and 6 at 0: bit 0 clocks the noise from timer 1, and bit 1
--      mutes timer 1. Else they pick the timer that gets the volume.
--
-- Of the 6840's modes this has the two that the board uses, continuous with
-- one counter of 16 bits or two of 8. A timer counts the 6840's own clock or
-- the noise. The noise is a shift register of 128 bits, and a rise in the
-- middle of it is a count.
--
-- o_level is the sum of the volumes of the timers that are high.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity berzerk_effects is
   generic (
      -- the 6840 has CE_NUM of its clocks in CE_DEN of i_clk
      CE_NUM : positive;
      CE_DEN : positive
   );
   port (
      i_clk   : in  std_logic;
      i_reset : in  std_logic;
      i_we    : in  std_logic;                       -- one clock
      i_addr  : in  std_logic_vector(2 downto 0);
      i_data  : in  std_logic_vector(7 downto 0);
      o_level : out unsigned(4 downto 0) := (others => '0')
   );
end entity;

architecture rtl of berzerk_effects is

   -- the bits of a timer's control that do something here
   type control_t is record
      output : std_logic_vector(0 to 2);   -- 7: the timer is heard
      wait_0 : std_logic_vector(0 to 2);   -- 4: a new value waits for the end
      dual   : std_logic_vector(0 to 2);   -- 2: two counters of 8 bits
      own    : std_logic_vector(0 to 2);   -- 1: counts the 6840's clock
      -- 0: hold all the timers, set timer 1 with port 40, count every eighth
      bit_0  : std_logic_vector(0 to 2);
   end record;
   type count_t   is array (0 to 2) of unsigned(15 downto 0);
   type volume_t  is array (0 to 2) of unsigned(2 downto 0);

   -- what one clock of the 6840 does, one step in each of i_clk's
   type step_t is (WAITING, NOISE_1, TIMER_1, NOISE_2, TIMER_2, TIMER_3);

   signal acc       : natural range 0 to CE_DEN - 1 := 0;
   signal tick      : std_logic := '0';
   signal step      : step_t := WAITING;

   signal control   : control_t := (others => (others => '0'));
   signal reload    : count_t := (others => (others => '0'));
   signal count     : count_t := (others => (others => '0'));
   signal volume    : volume_t := (others => (others => '0'));
   signal high      : std_logic_vector(2 downto 0) := (others => '0');
   signal upper     : std_logic_vector(7 downto 0) := (others => '0');
   signal by_timer  : std_logic := '0';
   signal mute_1    : std_logic := '0';
   signal prescale  : unsigned(2 downto 0) := (others => '0');
   signal rise_1    : std_logic := '0';

   signal shifter   : std_logic_vector(127 downto 0) := (others => '1');
   signal feedback  : std_logic := '0';
   signal shift     : std_logic;
   signal noise_on  : std_logic;
   signal noise     : std_logic := '0';

   signal which     : natural range 0 to 2;
   signal clocked   : std_logic;
   signal now       : unsigned(15 downto 0);
   signal again     : unsigned(15 downto 0);
   signal now_next  : unsigned(15 downto 0);
   signal high_next : std_logic;

begin

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         tick <= '0';
         if acc >= CE_DEN - CE_NUM then
            acc  <= acc - (CE_DEN - CE_NUM);
            tick <= '1';
         else
            acc <= acc + CE_NUM;
         end if;
      end if;
   end process;

   ------------------------------------------------------------------
   -- noise
   ------------------------------------------------------------------

   noise_on <= not (control.own(0) and control.own(1) and control.own(2));
   shift    <= noise_on and not by_timer when step = NOISE_1 else
               noise_on and by_timer and rise_1 when step = NOISE_2 else '0';

   -- no reset: the noise need not start at the same place each time
   process (i_clk)
   begin
      if rising_edge(i_clk) then
         if shift = '1' then
            feedback <= shifter(127) xor shifter(95);
            shifter  <= shifter(126 downto 0) & (shifter(127) xor shifter(95) xor feedback);
         end if;
         if step = NOISE_1 or (step = NOISE_2 and by_timer = '1') then
            noise <= shift and shifter(63) and not shifter(64);
         end if;
      end if;
   end process;

   ------------------------------------------------------------------
   -- timers
   ------------------------------------------------------------------

   which <= 0 when step = TIMER_1 else 1 when step = TIMER_2 else 2;
   now   <= count(0) when which = 0 else count(1) when which = 1 else count(2);
   again <= reload(0) when which = 0 else reload(1) when which = 1 else reload(2);

   clocked <= '0' when step = WAITING or step = NOISE_1 or step = NOISE_2 else
              '0' when control.own(which) = '0' and noise = '0' else
              '0' when which = 2 and control.bit_0(2) = '1' and prescale /= 7 else '1';

   process (now, again, control, which, high)
   begin
      now_next  <= now - 1;
      high_next <= high(which);
      if control.dual(which) = '1' then
         -- high while the upper counter is at 0
         if now(7 downto 0) = 0 then
            now_next(7 downto 0) <= again(7 downto 0);
            now_next(15 downto 8) <= now(15 downto 8) - 1;
            if now(15 downto 8) = 0 then
               high_next <= '0';
               now_next  <= again;
            elsif now(15 downto 8) = 1 then
               high_next <= '1';
            end if;
         end if;
      elsif now = 0 then
         high_next <= not high(which);
         now_next  <= again;
      end if;
   end process;

   process (i_clk)
      variable n : natural range 0 to 2;
   begin
      if rising_edge(i_clk) then
         case step is
            when WAITING =>
               if tick = '1' and control.bit_0(0) = '0' then
                  step <= NOISE_1;
               end if;
            when NOISE_1 => step <= TIMER_1;
            when TIMER_1 => step <= NOISE_2;
            when NOISE_2 => step <= TIMER_2;
            when TIMER_2 => step <= TIMER_3;
            when TIMER_3 => step <= WAITING;
         end case;

         if step = TIMER_1 then
            rise_1 <= clocked and high_next and not high(0);
         end if;
         if step = TIMER_3 and (control.own(2) = '1' or noise = '1') then
            prescale <= prescale + 1;
         end if;
         if clocked = '1' then
            for m in 0 to 2 loop
               if m = which then
                  count(m) <= now_next;
                  high(m)  <= high_next;
               end if;
            end loop;
         end if;

         if i_we = '1' then
            case i_addr is
               when "000" | "001" =>
                  if i_addr(0) = '1' then
                     n := 1;
                  elsif control.bit_0(1) = '1' then
                     n := 0;
                  else
                     n := 2;
                  end if;
                  control.output(n) <= i_data(7);
                  control.wait_0(n) <= i_data(4);
                  control.dual(n)   <= i_data(2);
                  control.own(n)    <= i_data(1);
                  control.bit_0(n)  <= i_data(0);
               when "010" =>
                  upper <= i_data;
               when "011" | "101" | "111" =>
                  if i_addr = "011" then
                     n := 0;
                  elsif i_addr = "101" then
                     n := 1;
                  else
                     n := 2;
                  end if;
                  for m in 0 to 2 loop
                     if m = n then
                        reload(m) <= unsigned(upper) & unsigned(i_data);
                        if control.wait_0(m) = '0' then
                           count(m) <= unsigned(upper) & unsigned(i_data);
                        end if;
                     end if;
                  end loop;
               when "110" =>
                  case i_data(7 downto 6) is
                     when "00" =>
                        by_timer <= i_data(0);
                        mute_1   <= i_data(1);
                     when "01"   => volume(0) <= unsigned(i_data(2 downto 0));
                     when "10"   => volume(1) <= unsigned(i_data(2 downto 0));
                     when others => volume(2) <= unsigned(i_data(2 downto 0));
                  end case;
               when others =>
                  null;
            end case;
         end if;

         if i_reset = '1' then
            step     <= WAITING;
            control  <= (others => (others => '0'));
            volume   <= (others => (others => '0'));
            high     <= (others => '0');
            by_timer <= '0';
            mute_1   <= '0';
         end if;
      end if;
   end process;

   process (i_clk)
      variable sum : unsigned(4 downto 0);
   begin
      if rising_edge(i_clk) then
         sum := (others => '0');
         for n in 0 to 2 loop
            if high(n) = '1' and control.output(n) = '1' and not (n = 0 and mute_1 = '1') then
               sum := sum + volume(n);
            end if;
         end loop;
         if control.bit_0(0) = '1' then
            sum := (others => '0');
         end if;
         o_level <= sum;
      end if;
   end process;

end architecture;
