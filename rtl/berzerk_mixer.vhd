-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The sum of the effects and the speech, as samples.
--
-- Each sample is the average of the sound over the sample's own time. The
-- effects are square waves and noise far above half the sample rate, and a
-- value taken at one moment would turn them into other tones.
--
-- A step of the speech is 9/8 as loud as one of the effects.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity berzerk_mixer is
   generic (
      -- 1000: the scale at the end is for that number
      SAMPLE_CLOCKS : positive
   );
   port (
      i_clk     : in  std_logic;
      i_reset   : in  std_logic;
      i_effects : in  unsigned(4 downto 0);   -- 0 to 21
      i_speech  : in  signed(6 downto 0);     -- -49 to 56
      o_audio   : out std_logic_vector(15 downto 0) := (others => '0')
   );
end entity;

architecture rtl of berzerk_mixer is

   signal count : natural range 0 to SAMPLE_CLOCKS - 1 := 0;
   signal level : signed(10 downto 0) := (others => '0');
   signal sum   : signed(20 downto 0) := (others => '0');
   signal whole : signed(20 downto 0) := (others => '0');

begin

   process (i_clk)
      variable scaled : signed(22 downto 0);
   begin
      if rising_edge(i_clk) then
         level <= resize(signed('0' & i_effects) & "000", 11)
                  + resize(i_speech & "000", 11) + resize(i_speech, 11);
         if count = SAMPLE_CLOCKS - 1 then
            count <= 0;
            whole <= sum;
            sum   <= resize(level, 21);
         else
            count <= count + 1;
            sum   <= sum + level;
         end if;

         -- 1000 x 672, the largest, gives 31500
         scaled  := resize(whole & '0', 23) + resize(whole, 23);
         o_audio <= std_logic_vector(resize(scaled(22 downto 6), 16));

         if i_reset = '1' then
            sum   <= (others => '0');
            whole <= (others => '0');
         end if;
      end if;
   end process;

end architecture;
