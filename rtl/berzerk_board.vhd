-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The Berzerk board: the Z80 at 2.5 MHz, its memory map, the interrupts, the
-- magic RAM, and the video and sound parts.
--
--   0000 to 07FF  program ROM
--   0800 to 0BFF  RAM with a battery on the board, and again at 0C00
--   1000 to 37FF  program ROM. 3800 to 3FFF is an empty socket: FF.
--   4000 to 5FFF  the picture, and the program's RAM in the lines above it
--   6000 to 7FFF  the same RAM through the magic RAM's logic, for writes
--   8000 to 87FF  colour RAM, and again up to BFFF
--
--   ports 40 to 47  sound: 44 is the speech chip, and reads bit 6 at 1 when it
--                   is ready. The others are for berzerk_effects.
--   48, 49, 4A      player 1, coins and starts, player 2
--   4B              write: the magic RAM's control
--   4C, 4D          NMI on and off, by a read or a write
--   4E              read: bit 7 at 1 for a hit, bit 0 in the vertical blanking
--   4F              write: bit 0, interrupt on
--   60 to 65        switches F3, F2, F6, F5, F4 and SW2, and again up to 7D
--
-- The board's lamp (66, 67), its second sound board (50 to 57) and the timer
-- values that a read of 40 to 47 gives on the board are not in this core. The
-- program does not read the timers.
--
-- The magic RAM. A write through it shifts the byte right by 0 to 7 bits, with
-- the bits that fell out of the byte before it at the left, turns it round if
-- the program asks for that, and combines it with what is in the RAM, by one
-- of a 74181's 16 logic functions. A bit that is 1 both in the shifted byte
-- and in the RAM is a hit. A write to 4B forgets the last byte and the hit.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity berzerk_board is
   generic (
      CPU_CLOCKS    : positive;   -- of i_clk in one of the CPU's
      PIXEL_CLOCKS  : positive;
      EFFECTS_NUM   : positive;   -- the 6840 has EFFECTS_NUM of its clocks in
      EFFECTS_DEN   : positive;   -- EFFECTS_DEN of i_clk
      SAMPLE_CLOCKS : positive
   );
   port (
      i_clk         : in  std_logic;
      i_reset       : in  std_logic;
      i_show        : in  std_logic;

      i_player      : in  std_logic_vector(7 downto 0);
      i_system      : in  std_logic_vector(7 downto 0);
      i_f2          : in  std_logic_vector(7 downto 0);
      i_f3          : in  std_logic_vector(7 downto 0);
      i_f4          : in  std_logic_vector(7 downto 0);
      i_sw2         : in  std_logic_vector(7 downto 0);

      i_load_addr   : in  std_logic_vector(13 downto 0);
      i_load_data   : in  std_logic_vector(7 downto 0);
      i_prog_we     : in  std_logic;
      i_speech_we   : in  std_logic;

      o_ce_pix      : out std_logic;
      o_r           : out std_logic_vector(7 downto 0);
      o_g           : out std_logic_vector(7 downto 0);
      o_b           : out std_logic_vector(7 downto 0);
      o_hsync       : out std_logic;
      o_vsync       : out std_logic;
      o_hblank      : out std_logic;
      o_vblank      : out std_logic;

      o_audio       : out std_logic_vector(15 downto 0)
   );
end entity;

architecture rtl of berzerk_board is

   signal ce_count     : natural range 0 to CPU_CLOCKS - 1 := 0;
   signal ce_cpu       : std_logic := '0';
   signal reset_n      : std_logic := '0';

   -- the CPU's bus
   signal m1_n         : std_logic;
   signal mreq_n       : std_logic;
   signal iorq_n       : std_logic;
   signal rd_n         : std_logic;
   signal wr_n         : std_logic;
   signal cpu_a        : std_logic_vector(15 downto 0);
   signal cpu_do       : std_logic_vector(7 downto 0);
   signal a            : std_logic_vector(15 downto 0) := (others => '0');
   signal at_io        : std_logic := '0';
   signal at_vector    : std_logic := '0';
   signal at_mem       : std_logic_vector(15 downto 11) := (others => '0');
   signal do           : std_logic_vector(7 downto 0) := (others => '0');
   signal di           : std_logic_vector(7 downto 0) := (others => '0');
   signal acknowledge  : std_logic := '0';
   signal io           : std_logic := '0';
   signal io_rd        : std_logic := '0';
   signal mem_wr       : std_logic := '0';
   signal io_wr        : std_logic := '0';
   signal mem_wr_d     : std_logic := '0';
   signal io_wr_d      : std_logic := '0';
   signal port_we      : std_logic;                    -- one clock
   signal write_step   : std_logic_vector(1 to 2) := "00";

   signal prog_addr    : std_logic_vector(13 downto 0);
   signal prog_data    : std_logic_vector(7 downto 0);
   signal prog_we      : std_logic;
   signal prog_we_0    : std_logic;
   signal prog_we_2    : std_logic;
   signal prog_we_3    : std_logic;
   signal prog_q_0     : std_logic_vector(7 downto 0);
   signal prog_q_2     : std_logic_vector(7 downto 0);
   signal prog_q_3     : std_logic_vector(7 downto 0);
   signal map_we       : std_logic;
   signal map_data     : std_logic_vector(7 downto 0);
   signal map_q        : std_logic_vector(7 downto 0);
   signal col_we       : std_logic;
   signal col_q        : std_logic_vector(7 downto 0);

   -- interrupts
   signal irq_on       : std_logic := '0';
   signal nmi_on       : std_logic := '0';
   signal int_n        : std_logic := '1';
   signal nmi_n        : std_logic := '1';
   signal nmi_length   : unsigned(1 downto 0) := (others => '0');
   signal irq          : std_logic;
   signal nmi          : std_logic;
   signal v256         : std_logic;

   -- magic RAM
   signal magic        : std_logic_vector(7 downto 0) := (others => '0');
   signal last_byte    : std_logic_vector(6 downto 0) := (others => '0');
   signal hit          : std_logic := '0';
   signal shifted      : std_logic_vector(7 downto 0) := (others => '0');
   signal combined     : std_logic_vector(7 downto 0) := (others => '0');

   -- video
   signal show_addr    : std_logic_vector(12 downto 0);
   signal show_data    : std_logic_vector(7 downto 0);
   signal tint_addr    : std_logic_vector(10 downto 0);
   signal tint_data    : std_logic_vector(7 downto 0);

   -- sound
   signal effects_we   : std_logic;
   signal speech_we    : std_logic;
   signal speech_busy  : std_logic;
   signal speech_at    : std_logic_vector(11 downto 0);
   signal speech_addr  : std_logic_vector(11 downto 0);
   signal speech_q     : std_logic_vector(7 downto 0);
   signal effects      : unsigned(4 downto 0);
   signal speech       : signed(6 downto 0);

begin

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         ce_cpu <= '0';
         if ce_count = CPU_CLOCKS - 1 then
            ce_count <= 0;
            ce_cpu   <= '1';
         else
            ce_count <= ce_count + 1;
         end if;
         reset_n <= not i_reset;
      end if;
   end process;

   ------------------------------------------------------------------
   -- CPU
   ------------------------------------------------------------------

   cpu : entity work.T80sed
   port map (
      RESET_n => reset_n,
      CLK_n   => i_clk,
      CLKEN   => ce_cpu,
      WAIT_n  => '1',
      INT_n   => int_n,
      NMI_n   => nmi_n,
      BUSRQ_n => '1',
      M1_n    => m1_n,
      MREQ_n  => mreq_n,
      IORQ_n  => iorq_n,
      RD_n    => rd_n,
      WR_n    => wr_n,
      RFSH_n  => open,
      HALT_n  => open,
      BUSAK_n => open,
      A       => cpu_a,
      DI      => di,
      DO      => cpu_do
   );

   -- The T80 has an asynchronous reset, which must not reach the block RAMs, so
   -- its bus goes through registers without one.
   process (i_clk)
   begin
      if rising_edge(i_clk) then
         a           <= cpu_a;
         do          <= cpu_do;
         acknowledge <= not m1_n and not iorq_n;
         io          <= not iorq_n;
         io_rd       <= not iorq_n and not rd_n and m1_n;
         mem_wr      <= not mreq_n and not wr_n;
         io_wr       <= not iorq_n and not wr_n;
         mem_wr_d    <= mem_wr;
         io_wr_d     <= io_wr;
         -- the address is there a clock of the CPU before the write, so the
         -- memories already show what they hold
         write_step  <= (mem_wr and not mem_wr_d) & write_step(1);
      end if;
   end process;

   port_we <= io_wr and not io_wr_d;

   -- what the CPU reads. The at_ signals are for the address that the memories'
   -- data belongs to. With a, io and acknowledge in their place, Vivado drives
   -- the memories' enables from the T80's own registers, ahead of those above.
   process (i_clk)
   begin
      if rising_edge(i_clk) then
         at_mem    <= a(15 downto 11);
         at_io     <= io;
         at_vector <= acknowledge;
         di        <= x"00";
         if at_vector = '1' then
            di <= x"FC";
         elsif at_io = '1' then
            if a(7 downto 4) = "0100" then
               case a(3 downto 0) is
                  when x"4"   => di <= '0' & not speech_busy & "000000";
                  when x"8"   => di <= i_player;
                  when x"9"   => di <= i_system;
                  when x"A"   => di <= x"FF";    -- an upright cabinet
                  when x"E"   => di <= hit & "000000" & v256;
                  when others => null;
               end case;
            elsif a(7 downto 5) = "011" then
               case a(2 downto 0) is
                  when "000"  => di <= i_f3;
                  when "001"  => di <= i_f2;
                  when "010"  => di <= x"F0";    -- coin slots 2 and 3
                  when "011"  => di <= x"F0";
                  when "100"  => di <= i_f4;
                  when "101"  => di <= i_sw2;
                  when others => null;
               end case;
            end if;
         else
            case at_mem(15 downto 14) is
               when "00" =>
                  if at_mem(13) = '0' then
                     di <= prog_q_0;
                  elsif at_mem(12) = '0' then
                     di <= prog_q_2;
                  elsif at_mem(11) = '0' then
                     di <= prog_q_3;
                  else
                     di <= x"FF";
                  end if;
               when "01"   => di <= map_q;
               when "10"   => di <= col_q;
               when others => null;
            end case;
         end if;
      end if;
   end process;

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         if irq = '1' and irq_on = '1' then
            int_n <= '0';
         elsif acknowledge = '1' then
            int_n <= '1';
         end if;

         -- long enough for the CPU to see
         if nmi = '1' and nmi_on = '1' then
            nmi_n      <= '0';
            nmi_length <= "11";
         elsif ce_cpu = '1' then
            nmi_length <= nmi_length - 1;
            if nmi_length = 0 then
               nmi_n      <= '1';
               nmi_length <= "00";
            end if;
         end if;

         if (io_rd = '1' or io_wr = '1') and a(7 downto 1) = "0100110" then
            nmi_on <= not a(0);
         end if;
         if port_we = '1' and a(7 downto 0) = x"4F" then
            irq_on <= do(0);
         end if;

         if i_reset = '1' then
            irq_on <= '0';
            nmi_on <= '0';
            int_n  <= '1';
            nmi_n  <= '1';
         end if;
      end if;
   end process;

   ------------------------------------------------------------------
   -- magic RAM
   ------------------------------------------------------------------

   process (i_clk)
      variable wide : std_logic_vector(14 downto 0);
      variable part : std_logic_vector(7 downto 0);
      variable p    : std_logic;
      variable g    : std_logic;
   begin
      if rising_edge(i_clk) then
         wide := std_logic_vector(shift_right(unsigned(last_byte & do),
                                              to_integer(unsigned(magic(2 downto 0)))));
         part := wide(7 downto 0);
         if magic(3) = '1' then
            for n in 0 to 7 loop
               part(n) := wide(7 - n);
            end loop;
         end if;
         shifted <= part;

         -- the 74181's output goes to the RAM upside down
         for n in 0 to 7 loop
            p := not (shifted(n) or (map_q(n) and magic(4)) or (not map_q(n) and magic(5)));
            g := not ((shifted(n) and not map_q(n) and magic(6))
                      or (shifted(n) and map_q(n) and magic(7)));
            combined(n) <= p xor g;
         end loop;

         if write_step(2) = '1' and a(15 downto 13) = "011" then
            if (shifted and map_q) /= x"00" then
               hit <= '1';
            end if;
            last_byte <= do(6 downto 0);
         end if;
         if port_we = '1' and a(7 downto 0) = x"4B" then
            magic     <= do;
            last_byte <= (others => '0');
            hit       <= '0';
         end if;
         if i_reset = '1' then
            magic <= (others => '0');
         end if;
      end if;
   end process;

   ------------------------------------------------------------------
   -- memories
   ------------------------------------------------------------------

   -- the CPU is in reset while a program loads
   prog_addr <= i_load_addr when i_reset = '1' else
                a(13 downto 11) & '0' & a(9 downto 0) when a(13 downto 11) = "001" else
                a(13 downto 0);
   prog_data <= i_load_data when i_reset = '1' else do;
   prog_we   <= i_prog_we when i_reset = '1' else
                write_step(2) when a(15 downto 11) = "00001" else '0';

   prog_we_0 <= prog_we when prog_addr(13) = '0' else '0';
   prog_we_2 <= prog_we when prog_addr(13 downto 12) = "10" else '0';
   prog_we_3 <= prog_we when prog_addr(13 downto 11) = "110" else '0';

   -- 0000 to 1FFF, 2000 to 2FFF and 3000 to 37FF
   prog_0 : entity work.berzerk_ram_1
   generic map (ADDR_BITS => 13)
   port map (
      i_clk  => i_clk,
      i_we   => prog_we_0,
      i_addr => prog_addr(12 downto 0),
      i_data => prog_data,
      o_data => prog_q_0
   );

   prog_2 : entity work.berzerk_ram_1
   generic map (ADDR_BITS => 12)
   port map (
      i_clk  => i_clk,
      i_we   => prog_we_2,
      i_addr => prog_addr(11 downto 0),
      i_data => prog_data,
      o_data => prog_q_2
   );

   prog_3 : entity work.berzerk_ram_1
   generic map (ADDR_BITS => 11)
   port map (
      i_clk  => i_clk,
      i_we   => prog_we_3,
      i_addr => prog_addr(10 downto 0),
      i_data => prog_data,
      o_data => prog_q_3
   );

   map_we   <= write_step(2) and not a(15) and a(14) and not i_reset;
   map_data <= combined when a(13) = '1' else do;

   picture : entity work.berzerk_ram
   generic map (ADDR_BITS => 13)
   port map (
      i_clk    => i_clk,
      i_we     => map_we,
      i_addr_a => a(12 downto 0),
      i_data_a => map_data,
      o_data_a => map_q,
      i_addr_b => show_addr,
      o_data_b => show_data
   );

   col_we <= write_step(2) and a(15) and not a(14) and not i_reset;

   colours : entity work.berzerk_ram
   generic map (ADDR_BITS => 11)
   port map (
      i_clk    => i_clk,
      i_we     => col_we,
      i_addr_a => a(10 downto 0),
      i_data_a => do,
      o_data_a => col_q,
      i_addr_b => tint_addr,
      o_data_b => tint_data
   );

   speech_addr <= i_load_addr(11 downto 0) when i_reset = '1' else speech_at;

   words : entity work.berzerk_ram_1
   generic map (ADDR_BITS => 12)
   port map (
      i_clk  => i_clk,
      i_we   => i_speech_we,
      i_addr => speech_addr,
      i_data => i_load_data,
      o_data => speech_q
   );

   ------------------------------------------------------------------
   -- video and sound
   ------------------------------------------------------------------

   video : entity work.berzerk_video
   generic map (PIXEL_CLOCKS => PIXEL_CLOCKS)
   port map (
      i_clk      => i_clk,
      i_show     => i_show,
      o_map_addr => show_addr,
      i_map_data => show_data,
      o_col_addr => tint_addr,
      i_col_data => tint_data,
      o_irq      => irq,
      o_nmi      => nmi,
      o_v256     => v256,
      o_ce_pix   => o_ce_pix,
      o_r        => o_r,
      o_g        => o_g,
      o_b        => o_b,
      o_hsync    => o_hsync,
      o_vsync    => o_vsync,
      o_hblank   => o_hblank,
      o_vblank   => o_vblank
   );

   effects_we <= port_we when a(7 downto 3) = "01000" and a(2 downto 0) /= "100" else '0';
   speech_we  <= port_we when a(7 downto 0) = x"44" else '0';

   beeps : entity work.berzerk_effects
   generic map (CE_NUM => EFFECTS_NUM, CE_DEN => EFFECTS_DEN)
   port map (
      i_clk   => i_clk,
      i_reset => i_reset,
      i_we    => effects_we,
      i_addr  => a(2 downto 0),
      i_data  => do,
      o_level => effects
   );

   voice : entity work.berzerk_speech
   port map (
      i_clk      => i_clk,
      i_reset    => i_reset,
      i_ce_2m5   => ce_cpu,
      i_we       => speech_we,
      i_data     => do,
      o_busy     => speech_busy,
      o_rom_addr => speech_at,
      i_rom_data => speech_q,
      o_level    => speech
   );

   mixer : entity work.berzerk_mixer
   generic map (SAMPLE_CLOCKS => SAMPLE_CLOCKS)
   port map (
      i_clk     => i_clk,
      i_reset   => i_reset,
      i_effects => effects,
      i_speech  => speech,
      o_audio   => o_audio
   );

end architecture;
