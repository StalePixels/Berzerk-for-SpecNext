-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The board's inputs, from the pads, the keyboard and the switches.
--
-- An upright cabinet has one joystick, and the players take turns with it. The
-- second joystick is for a cocktail table, and this core has none.
--
-- The player's port and the coin and start port read 0 for what is pressed.
-- The two buttons of SW2 read 1. A switch bit that the board has and the
-- program does not use reads as on the board with that switch off.

library ieee;
use ieee.std_logic_1164.all;

entity berzerk_controls is
   port (
      i_clk         : in  std_logic;

      -- the left pad, with the arrow keys and Space, two buttons of the right
      -- one, and the shell's key events
      joystick_0    : in  std_logic_vector(7 downto 0);
      i_right_a     : in  std_logic;
      i_right_start : in  std_logic;
      ps2_key       : in  std_logic_vector(10 downto 0);

      -- the DIP switches, from berzerk_loader
      i_bonus       : in  std_logic_vector(1 downto 0);
      i_colour_test : in  std_logic;
      i_language    : in  std_logic_vector(1 downto 0);
      i_tests       : in  std_logic_vector(1 downto 0);
      i_coinage     : in  std_logic_vector(3 downto 0);

      -- the ports as the CPU reads them
      o_player      : out std_logic_vector(7 downto 0);
      o_system      : out std_logic_vector(7 downto 0);
      o_f2          : out std_logic_vector(7 downto 0);
      o_f3          : out std_logic_vector(7 downto 0);
      o_f4          : out std_logic_vector(7 downto 0);
      o_sw2         : out std_logic_vector(7 downto 0)
   );
end entity;

architecture rtl of berzerk_controls is

   -- bits of joystick_0
   constant RIGHT  : natural := 0;
   constant LEFT   : natural := 1;
   constant DOWN   : natural := 2;
   constant UP     : natural := 3;
   constant FIRE_B : natural := 4;
   constant FIRE_C : natural := 5;
   constant PAD_A  : natural := 6;
   constant START  : natural := 7;

   signal event_d : std_logic := '0';
   signal key_1   : std_logic := '0';   -- 1 player start
   signal key_2   : std_logic := '0';   -- 2 players start
   signal key_5   : std_logic := '0';   -- coin
   signal key_9   : std_logic := '0';   -- free game
   signal key_f1  : std_logic := '0';   -- bookkeeping

   signal stick   : std_logic_vector(4 downto 0) := (others => '1');
   signal start_1 : std_logic := '1';
   signal start_2 : std_logic := '1';
   signal coin    : std_logic := '1';

begin

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         event_d <= ps2_key(10);
         if ps2_key(10) /= event_d then
            case ps2_key(8 downto 0) is
               when '0' & x"16" => key_1  <= ps2_key(9);
               when '0' & x"1E" => key_2  <= ps2_key(9);
               when '0' & x"2E" => key_5  <= ps2_key(9);
               when '0' & x"46" => key_9  <= ps2_key(9);
               when '0' & x"05" => key_f1 <= ps2_key(9);
               when others      => null;
            end case;
         end if;
      end if;
   end process;

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         stick(0) <= not joystick_0(LEFT);
         stick(1) <= not joystick_0(RIGHT);
         stick(2) <= not joystick_0(UP);
         stick(3) <= not joystick_0(DOWN);
         stick(4) <= not (joystick_0(FIRE_B) or joystick_0(FIRE_C));

         start_1  <= not (key_1 or joystick_0(START));
         start_2  <= not (key_2 or i_right_start);
         coin     <= not (key_5 or joystick_0(PAD_A) or i_right_a);
      end if;
   end process;

   o_player <= "111" & stick;
   o_system <= coin & "11111" & start_2 & start_1;

   o_f2  <= i_bonus & "1111" & i_colour_test & i_colour_test;
   o_f3  <= i_language & "1111" & i_tests;
   o_f4  <= "1111" & i_coinage;
   o_sw2 <= key_f1 & "111111" & key_9;

end architecture;
