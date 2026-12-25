-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The core, as the shell sees it: the loader, the controls and the board.
--
-- Until a whole game is there the board stays in reset and the picture is
-- black. The raster never stops, so the menu shows and HDMI keeps its signal
-- while a game loads.
--
-- keyb_col, nmi_press, settings and the upper joystick bits are the shell's
-- to give and not read here, so the tools warn about them.

library ieee;
use ieee.std_logic_1164.all;

use work.core_build_pkg.all;

entity core_top is
   port (
      clk            : in  std_logic_vector(CORE_CLOCKS - 1 downto 0);
      reset          : in  std_logic;

      ce_pix         : out std_logic;
      R              : out std_logic_vector(7 downto 0);
      G              : out std_logic_vector(7 downto 0);
      B              : out std_logic_vector(7 downto 0);
      HSync          : out std_logic;
      VSync          : out std_logic;
      HBlank         : out std_logic;
      VBlank         : out std_logic;

      AUDIO_L        : out std_logic_vector(15 downto 0);
      AUDIO_R        : out std_logic_vector(15 downto 0);
      AUDIO_S        : out std_logic;

      joystick_0     : in  std_logic_vector(31 downto 0);
      joystick_1     : in  std_logic_vector(31 downto 0);
      ps2_key        : in  std_logic_vector(10 downto 0);
      keyb_row       : out std_logic_vector(7 downto 0);
      keyb_col       : in  std_logic_vector(6 downto 0);
      nmi_press      : in  std_logic;
      settings       : in  std_logic_vector(4 downto 0);

      ioctl_download : in  std_logic;
      ioctl_index    : in  std_logic_vector(7 downto 0);
      ioctl_addr     : in  std_logic_vector(26 downto 0);
      ioctl_dout     : in  std_logic_vector(7 downto 0);
      ioctl_wr       : in  std_logic;
      ioctl_wait     : out std_logic
   );
end entity;

architecture rtl of core_top is

   signal load_addr   : std_logic_vector(13 downto 0);
   signal load_data   : std_logic_vector(7 downto 0);
   signal prog_we     : std_logic;
   signal speech_we   : std_logic;
   signal bonus       : std_logic_vector(1 downto 0);
   signal colour_test : std_logic;
   signal language    : std_logic_vector(1 downto 0);
   signal tests       : std_logic_vector(1 downto 0);
   signal coinage     : std_logic_vector(3 downto 0);
   signal ready       : std_logic;
   signal restart     : std_logic;

   signal player      : std_logic_vector(7 downto 0);
   signal coins       : std_logic_vector(7 downto 0);
   signal f2          : std_logic_vector(7 downto 0);
   signal f3          : std_logic_vector(7 downto 0);
   signal f4          : std_logic_vector(7 downto 0);
   signal sw2         : std_logic_vector(7 downto 0);
   signal board_reset : std_logic := '1';
   signal audio       : std_logic_vector(15 downto 0);

begin

   loader : entity work.berzerk_loader
   port map (
      i_clk          => clk(0),
      ioctl_download => ioctl_download,
      ioctl_index    => ioctl_index,
      ioctl_addr     => ioctl_addr,
      ioctl_dout     => ioctl_dout,
      ioctl_wr       => ioctl_wr,
      o_addr         => load_addr,
      o_data         => load_data,
      o_prog_we      => prog_we,
      o_speech_we    => speech_we,
      o_bonus        => bonus,
      o_colour_test  => colour_test,
      o_language     => language,
      o_tests        => tests,
      o_coinage      => coinage,
      o_ready        => ready,
      o_restart      => restart
   );

   controls : entity work.berzerk_controls
   port map (
      i_clk         => clk(0),
      joystick_0    => joystick_0(7 downto 0),
      i_right_a     => joystick_1(6),
      i_right_start => joystick_1(7),
      ps2_key       => ps2_key,
      i_bonus       => bonus,
      i_colour_test => colour_test,
      i_language    => language,
      i_tests       => tests,
      i_coinage     => coinage,
      o_player      => player,
      o_system      => coins,
      o_f2          => f2,
      o_f3          => f3,
      o_f4          => f4,
      o_sw2         => sw2
   );

   process (clk(0))
   begin
      if rising_edge(clk(0)) then
         board_reset <= reset or restart or not ready;
      end if;
   end process;

   -- The clocks from 50 MHz: 2.5 MHz for the CPU and the speech chip, 5 MHz for
   -- the pixels, and 3.579545 MHz / 4 = 50 MHz x 63 / 3520 for the 6840.
   board : entity work.berzerk_board
   generic map (
      CPU_CLOCKS    => 20,
      PIXEL_CLOCKS  => 10,
      EFFECTS_NUM   => 63,
      EFFECTS_DEN   => 3520,
      SAMPLE_CLOCKS => CORE_CLOCK_HZ(0) / AUDIO_SAMPLE_RATE
   )
   port map (
      i_clk       => clk(0),
      i_reset     => board_reset,
      i_show      => ready,
      i_player    => player,
      i_system    => coins,
      i_f2        => f2,
      i_f3        => f3,
      i_f4        => f4,
      i_sw2       => sw2,
      i_load_addr => load_addr,
      i_load_data => load_data,
      i_prog_we   => prog_we,
      i_speech_we => speech_we,
      o_ce_pix    => ce_pix,
      o_r         => R,
      o_g         => G,
      o_b         => B,
      o_hsync     => HSync,
      o_vsync     => VSync,
      o_hblank    => HBlank,
      o_vblank    => VBlank,
      o_audio     => audio
   );

   AUDIO_L    <= audio;
   AUDIO_R    <= audio;
   AUDIO_S    <= '1';
   keyb_row   <= (others => '1');
   ioctl_wait <= '0';

end architecture;
