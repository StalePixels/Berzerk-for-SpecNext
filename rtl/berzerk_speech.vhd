-- Berzerk for SpecNext
-- SPDX-License-Identifier: MPL-2.0
--
-- The S14001A speech chip, and the board's circuit that sets its clock.
--
-- The speech ROM has three kinds of data:
--   000 to 07F  for each of the 64 words, two bytes: the address of its first
--               syllable, 12 bits, at the top
--   syllables   two bytes each: the address of its sound, in steps of 16
--               bytes, and then its control bits: last one of the word (7),
--               voiced (6), silent (5), and the start values of the counter
--               for its length (4 to 2) and for the repeats (1 and 0)
--   sounds      delta values of two bits, 32 in a block of 8 bytes
--
-- A pitch period is four quarters of 32 samples. A voiced one plays a block
-- forwards, then the same block backwards, and is silent for the two quarters
-- after. It repeats, and then the next block follows. A sound that is not
-- voiced plays a block in each quarter and repeats nothing.
--
-- A delta value and the one before it pick a step of 0, 1 or 3, up or down.
-- The output has 4 bits with its rest at 7.
--
-- The chip does one step in every second clock. Its clock is 2.5 MHz, divided
-- by 9 to 16 as the program asks and then by 8.

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity berzerk_speech is
   port (
      i_clk      : in  std_logic;
      i_reset    : in  std_logic;
      i_ce_2m5   : in  std_logic;

      -- one clock: port 44, bits 7 and 6 at 0 for a word, or 01 for the
      -- volume (5 to 3) and the clock (2 to 0)
      i_we       : in  std_logic;
      i_data     : in  std_logic_vector(7 downto 0);
      o_busy     : out std_logic := '0';

      -- the ROM answers a clock after the address
      o_rom_addr : out std_logic_vector(11 downto 0);
      i_rom_data : in  std_logic_vector(7 downto 0);

      -- output, from its rest, times the volume: -49 to 56
      o_level    : out signed(6 downto 0) := (others => '0')
   );
end entity;

architecture rtl of berzerk_speech is

   type state_t is (
      IDLE,
      WORD,       -- the word's place in the table
      TABLE_1,    -- the address of its first syllable, upper 8 bits
      TABLE_2,    -- and lower 4
      SOUND_AT,   -- the syllable's first byte
      CONTROL,    -- its second
      PLAY,
      LAST
   );

   signal state    : state_t := IDLE;

   signal rate     : unsigned(2 downto 0) := (others => '0');
   signal volume   : unsigned(2 downto 0) := (others => '0');
   signal divider  : unsigned(3 downto 0) := (others => '0');
   signal by_16    : unsigned(3 downto 0) := (others => '0');
   signal go       : std_logic := '0';

   signal number   : std_logic_vector(5 downto 0) := (others => '0');
   signal rom_addr : std_logic_vector(11 downto 0) := (others => '0');
   signal syllable : unsigned(11 downto 0) := (others => '0');
   signal blk      : unsigned(8 downto 0) := (others => '0');
   signal pos      : unsigned(4 downto 0) := (others => '0');
   signal stop     : std_logic := '0';
   signal voiced   : std_logic := '0';
   signal silent   : std_logic := '0';
   signal repeats  : std_logic_vector(1 downto 0) := (others => '0');
   -- 6 to 4 length, 3 to 2 repeats, 1 to 0 quarter
   signal count    : unsigned(6 downto 0) := (others => '0');
   signal old      : std_logic_vector(1 downto 0) := (others => '0');
   signal wave     : unsigned(3 downto 0) := "0111";

   -- the step for a delta value after another
   function step_of(first, second : std_logic_vector(1 downto 0)) return natural is
   begin
      if first(1) = first(0) then
         if first(1) = second(1) then
            return 3;
         else
            return 1;
         end if;
      elsif first(1) = second(1) then
         return 1;
      else
         return 0;
      end if;
   end function;

begin

   o_rom_addr <= rom_addr;

   ------------------------------------------------------------------
   -- clock and volume
   ------------------------------------------------------------------

   process (i_clk)
   begin
      if rising_edge(i_clk) then
         go <= '0';
         if i_ce_2m5 = '1' then
            if divider = 15 then
               divider <= '0' & rate;
               by_16   <= by_16 + 1;
               if by_16 = 15 then
                  go <= '1';
               end if;
            else
               divider <= divider + 1;
            end if;
         end if;
         if i_reset = '1' then
            rate   <= (others => '0');
            volume <= (others => '0');
         elsif i_we = '1' and i_data(7 downto 6) = "01" then
            rate   <= unsigned(i_data(2 downto 0));
            volume <= unsigned(i_data(5 downto 3));
         end if;
      end if;
   end process;

   ------------------------------------------------------------------
   -- the chip
   ------------------------------------------------------------------

   process (i_clk)
      variable mirror     : std_logic;
      variable begins     : std_logic;
      variable at         : unsigned(1 downto 0);
      variable delta      : std_logic_vector(1 downto 0);
      variable before     : std_logic_vector(1 downto 0);
      variable step       : natural range 0 to 3;
      variable up         : std_logic;
      variable from       : unsigned(3 downto 0);
      variable moved      : unsigned(4 downto 0);
      variable next_blk   : unsigned(8 downto 0);
      variable next_pos   : unsigned(4 downto 0);
      variable next_count : unsigned(6 downto 0);
      variable read_pos   : unsigned(4 downto 0);
   begin
      if rising_edge(i_clk) then
         if go = '1' then
            wave <= "0111";
            case state is
               when IDLE =>
                  o_busy <= '0';

               when WORD =>
                  o_busy   <= '1';
                  rom_addr <= "00000" & number & '0';
                  state    <= TABLE_1;

               when TABLE_1 =>
                  syllable(11 downto 4) <= unsigned(i_rom_data);
                  rom_addr(0)           <= '1';
                  state                 <= TABLE_2;

               when TABLE_2 =>
                  syllable(3 downto 0) <= unsigned(i_rom_data(7 downto 4));
                  rom_addr             <= std_logic_vector(syllable(11 downto 4))
                                          & i_rom_data(7 downto 4);
                  state                <= SOUND_AT;

               when SOUND_AT =>
                  blk      <= unsigned(i_rom_data) & '0';
                  syllable <= syllable + 1;
                  rom_addr <= std_logic_vector(syllable + 1);
                  state    <= CONTROL;

               when CONTROL =>
                  stop     <= i_rom_data(7);
                  voiced   <= i_rom_data(6);
                  silent   <= i_rom_data(5);
                  repeats  <= i_rom_data(1 downto 0);
                  count    <= unsigned(i_rom_data(4 downto 0)) & "00";
                  pos      <= (others => '0');
                  syllable <= syllable + 1;
                  rom_addr <= std_logic_vector(blk) & "000";
                  state    <= PLAY;

               when PLAY =>
                  mirror := voiced and count(0);
                  begins := '0';
                  if pos = 0 then
                     begins := '1';
                  end if;

                  at := pos(1 downto 0) xor (mirror & mirror);
                  case at is
                     when "00"   => delta := i_rom_data(7 downto 6);
                     when "01"   => delta := i_rom_data(5 downto 4);
                     when "10"   => delta := i_rom_data(3 downto 2);
                     when others => delta := i_rom_data(1 downto 0);
                  end case;
                  before := old;
                  from   := wave;
                  if begins = '1' and count(1 downto 0) = 0 then
                     before := "10";
                     from   := "0111";
                  end if;
                  old <= delta;

                  if mirror = '0' then
                     step := step_of(delta, before);
                     up   := delta(1);
                  else
                     step := step_of(before, delta);
                     up   := not before(1);
                     if begins = '1' then
                        step := 0;
                     end if;
                  end if;

                  -- up, or down as up from the other end, and 15 at most
                  from  := from xor (not up & not up & not up & not up);
                  moved := ('0' & from) + step;
                  if moved(4) = '1' then
                     moved := "01111";
                  end if;
                  if silent = '0' and (voiced = '0' or count(1) = '0') then
                     wave <= moved(3 downto 0) xor (not up & not up & not up & not up);
                  end if;

                  next_pos   := pos + 1;
                  next_count := count;
                  next_blk   := blk;
                  if pos = 31 then
                     next_count := count + 1;
                     if voiced = '0' then
                        next_blk := blk + 1;
                     elsif count(3 downto 0) = 15 then
                        next_count(3 downto 0) := unsigned(repeats) & "00";
                        next_blk := blk + 1;
                     end if;
                  end if;
                  pos   <= next_pos;
                  count <= next_count;
                  blk   <= next_blk;

                  read_pos := next_pos;
                  if voiced = '1' and next_count(0) = '1' then
                     read_pos := not next_pos;
                  end if;
                  rom_addr <= std_logic_vector(next_blk & read_pos(4 downto 2));

                  if pos = 31 and count = 127 then
                     if stop = '1' then
                        state <= LAST;
                     else
                        rom_addr <= std_logic_vector(syllable);
                        state    <= SOUND_AT;
                     end if;
                  end if;

               when LAST =>
                  state <= IDLE;
            end case;
         end if;

         -- a new word breaks off the old one
         if i_we = '1' and i_data(7 downto 6) = "00" then
            number <= i_data(5 downto 0);
            state  <= WORD;
         end if;
         if i_reset = '1' then
            state  <= IDLE;
            wave   <= "0111";
            o_busy <= '0';
         end if;
      end if;
   end process;

   process (i_clk)
      variable swing : signed(4 downto 0);
      variable sum   : signed(6 downto 0);
   begin
      if rising_edge(i_clk) then
         swing := signed('0' & wave) - 7;
         sum   := (others => '0');
         for n in 0 to 2 loop
            if volume(n) = '1' then
               sum := sum + shift_left(resize(swing, 7), n);
            end if;
         end loop;
         o_level <= sum;
      end if;
   end process;

end architecture;
