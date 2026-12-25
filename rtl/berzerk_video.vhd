-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The timing of the picture, the board's interrupts, and the pixels.
--
-- A frame is 262 lines of 320 pixels at 5 MHz, 59.64 Hz. The visible part is
-- 256 x 224: pixels 0 to 255 of lines 32 to 255. core/core.ini has the same
-- numbers for the shell. The syncs put the game in the middle of a VGA
-- monitor's picture.
--
-- The picture is a bitmap, one bit a pixel. A colour byte covers 8 pixels in
-- 4 lines: its upper half has the colour of the left 4 pixels and its lower
-- half that of the right 4. The bits of a colour are red, green, blue and
-- bright, from bit 0. A pixel that is off is black.
--
-- The board has two interrupts a frame, in the middle of the picture and at
-- its end, and eight NMIs, one every 32 lines and one in the blanking.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity berzerk_video is
   generic (
      PIXEL_CLOCKS : positive
   );
   port (
      i_clk      : in  std_logic;
      i_show     : in  std_logic;

      -- the memories answer a clock after the address
      o_map_addr : out std_logic_vector(12 downto 0);
      i_map_data : in  std_logic_vector(7 downto 0);
      o_col_addr : out std_logic_vector(10 downto 0);
      i_col_data : in  std_logic_vector(7 downto 0);

      -- one clock each, at the start of a line
      o_irq      : out std_logic := '0';
      o_nmi      : out std_logic := '0';
      o_v256     : out std_logic := '0';   -- in the vertical blanking

      o_ce_pix   : out std_logic;
      o_r        : out std_logic_vector(7 downto 0) := (others => '0');
      o_g        : out std_logic_vector(7 downto 0) := (others => '0');
      o_b        : out std_logic_vector(7 downto 0) := (others => '0');
      o_hsync    : out std_logic := '0';
      o_vsync    : out std_logic := '0';
      o_hblank   : out std_logic := '1';
      o_vblank   : out std_logic := '1'
   );
end entity;

architecture rtl of berzerk_video is

   constant H_TOTAL   : natural := 320;
   constant H_SYNC    : natural := 262;
   constant H_SYNC_TO : natural := 300;
   constant V_TOTAL   : natural := 262;
   constant V_FIRST   : natural := 32;
   constant V_END     : natural := 256;
   constant V_SYNC    : natural := 7;
   constant V_SYNC_TO : natural := 9;

   signal count  : natural range 0 to PIXEL_CLOCKS - 1 := 0;
   signal ce     : std_logic := '0';
   signal h      : unsigned(8 downto 0) := (others => '0');
   signal v      : unsigned(8 downto 0) := (others => '0');
   signal blank  : std_logic;

   function level(on_bit, bright : std_logic) return std_logic_vector is
   begin
      if on_bit = '0' then
         return x"00";
      elsif bright = '1' then
         return x"FF";
      else
         return x"6C";
      end if;
   end function;

begin

   o_ce_pix <= ce;

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         ce    <= '0';
         o_irq <= '0';
         o_nmi <= '0';
         if count = PIXEL_CLOCKS - 1 then
            count <= 0;
            ce    <= '1';
         else
            count <= count + 1;
         end if;

         if ce = '1' then
            if h /= H_TOTAL - 1 then
               h <= h + 1;
            else
               h <= (others => '0');
               if v = V_TOTAL - 1 then
                  v <= (others => '0');
               else
                  v <= v + 1;
               end if;
            end if;

            if h = 0 then
               if v = 128 or v = V_END then
                  o_irq <= '1';
               end if;
               -- 16 is in the blanking. Lines 48 to 240 are in the picture.
               if v(8) = '0' and v(4 downto 0) = 16 then
                  o_nmi <= '1';
               end if;
               o_v256 <= blank;
            end if;
         end if;
      end if;
   end process;

   blank <= '1' when v < V_FIRST or v >= V_END else '0';

   o_map_addr <= std_logic_vector(v(7 downto 0) & h(7 downto 3));
   o_col_addr <= std_logic_vector(v(7 downto 2) & h(7 downto 3));

   -- a pixel lasts longer than the memories take
   process (i_clk)
      variable bit_on : std_logic;
      variable colour : std_logic_vector(3 downto 0);
   begin
      if rising_edge(i_clk) then
         if ce = '1' then
            bit_on := i_map_data(7 - to_integer(h(2 downto 0))) and i_show;
            if h(2) = '0' then
               colour := i_col_data(7 downto 4);
            else
               colour := i_col_data(3 downto 0);
            end if;
            o_r <= level(bit_on and colour(0), colour(3));
            o_g <= level(bit_on and colour(1), colour(3));
            o_b <= level(bit_on and colour(2), colour(3));

            o_hblank <= h(8);
            o_vblank <= blank;
            o_hsync  <= '0';
            o_vsync  <= '0';
            if h >= H_SYNC and h < H_SYNC_TO then
               o_hsync <= '1';
            end if;
            if v >= V_SYNC and v < V_SYNC_TO then
               o_vsync <= '1';
            end if;
         end if;
      end if;
   end process;

end architecture;
