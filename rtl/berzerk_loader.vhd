-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The game file, from the shell's download port.
--
-- A game file has its ROMs in one block, ioctl_index 0, in this order:
--   0x0000 to 0x2FFF  program: ROM0 to ROM5, for 0000 to 07FF and 1000 to
--                     37FF of the CPU
--   0x3000 to 0x3FFF  speech: 1C, 2C
-- games/ has the template. The shell then sends the DIP switches, three bytes
-- with ioctl_index 254: the board's F2, F3 and F4. The bits here are those that
-- the program uses, and bit 0 of F2 stands for both switches of the colour
-- test.
--
-- A load also clears the board's battery RAM: while ROM0 goes to 0000 to
-- 07FF, each byte is followed by a 0 for 0800 to 0FFF.
--
-- o_ready says that a whole game is there: every byte once and in order, no
-- more and no fewer, and then the DIP switches. The shell sends those only
-- when the file is good, so a load that stops half way, or is for another
-- core, leaves o_ready at 0, also after a reset of the core.
--
-- The program reads its test switches only when it starts, so o_restart asks
-- for a reset when one of them changes. It reads the other switches while it
-- runs.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity berzerk_loader is
   port (
      i_clk          : in  std_logic;

      ioctl_download : in  std_logic;
      ioctl_index    : in  std_logic_vector(7 downto 0);
      ioctl_addr     : in  std_logic_vector(26 downto 0);
      ioctl_dout     : in  std_logic_vector(7 downto 0);
      ioctl_wr       : in  std_logic;

      o_addr         : out std_logic_vector(13 downto 0);
      o_data         : out std_logic_vector(7 downto 0) := (others => '0');
      o_prog_we      : out std_logic := '0';
      o_speech_we    : out std_logic := '0';

      o_bonus        : out std_logic_vector(1 downto 0) := "11";    -- F2 7, 6
      o_colour_test  : out std_logic;                               -- F2 0
      o_language     : out std_logic_vector(1 downto 0) := "00";    -- F3 7, 6
      o_tests        : out std_logic_vector(1 downto 0);            -- F3 1, 0
      o_coinage      : out std_logic_vector(3 downto 0) := "0000";  -- F4 3 to 0
      o_ready        : out std_logic;
      o_restart      : out std_logic := '0'
   );
end entity;

architecture rtl of berzerk_loader is

   constant LAST      : natural := 16#3FFF#;
   constant INDEX_ROM : std_logic_vector(7 downto 0) := x"00";
   constant INDEX_DIP : std_logic_vector(7 downto 0) := x"FE";

   signal addr     : unsigned(26 downto 0);
   signal expected : unsigned(14 downto 0) := (others => '0');
   signal whole    : std_logic := '0';
   signal ready    : std_logic := '0';
   signal to_addr  : std_logic_vector(13 downto 0) := (others => '0');
   signal clear    : std_logic := '0';
   signal colour   : std_logic := '0';
   signal tests    : std_logic_vector(1 downto 0) := "00";

begin

   addr    <= unsigned(ioctl_addr);
   o_ready <= ready;
   o_addr  <= to_addr;

   o_colour_test <= colour;
   o_tests       <= tests;

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         o_prog_we   <= '0';
         o_speech_we <= '0';
         clear       <= '0';

         if ioctl_wr = '1' and ioctl_index = INDEX_ROM then
            ready   <= '0';
            whole   <= '0';
            to_addr <= ioctl_addr(13 downto 0);
            o_data  <= ioctl_dout;
            if (addr = 0 or (addr = expected and expected /= 0)) and addr <= LAST then
               expected <= addr(14 downto 0) + 1;
               if addr = LAST then
                  whole <= '1';
               end if;
               if addr(13 downto 12) = "11" then
                  o_speech_we <= '1';
               else
                  o_prog_we <= '1';
                  if addr(13 downto 11) = 0 then
                     clear <= '1';
                  else
                     to_addr(13 downto 11) <= std_logic_vector(addr(13 downto 11) + 1);
                  end if;
               end if;
            else
               -- not this core's file: nothing counts until address 0 again
               expected <= (others => '0');
            end if;
         elsif clear = '1' then
            to_addr(11) <= '1';
            o_data      <= x"00";
            o_prog_we   <= '1';
         end if;

         if ioctl_download = '0' then
            o_restart <= '0';
         end if;

         if ioctl_wr = '1' and ioctl_index = INDEX_DIP then
            if addr = 0 then
               o_bonus <= ioctl_dout(7 downto 6);
               colour  <= ioctl_dout(0);
               if ioctl_dout(0) /= colour then
                  o_restart <= '1';
               end if;
            elsif addr = 1 then
               o_language <= ioctl_dout(7 downto 6);
               tests      <= ioctl_dout(1 downto 0);
               if ioctl_dout(1 downto 0) /= tests then
                  o_restart <= '1';
               end if;
            elsif addr = 2 then
               o_coinage <= ioctl_dout(3 downto 0);
               ready     <= whole;
            end if;
         end if;
      end if;
   end process;

end architecture;
