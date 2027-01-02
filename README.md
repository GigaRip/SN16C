# SN-16C

A macOS emulator of the Hewlett-Packard HP-16C Computer Scientist calculator, written in SwiftUI.

![The SN-16C showing BEEFCAFE in hexadecimal](Screenshots/front.png)

SN-16C is an independent reimplementation, written from scratch from the HP-16C Owner's Handbook and checked against the behaviour of the original. It contains no HP ROM, firmware or other HP code, and it is not a product of, or affiliated with, Hewlett-Packard.

## What it does

- **Integer mode.** RPN stack with LSTx; hexadecimal, decimal, octal and binary; word sizes from 1 to 64 bits; 1's complement, 2's complement and unsigned arithmetic; carry and out-of-range flags.
- **Bit operations.** Shifts and rotates (including through carry and by a count), left-justify, masks, set/clear/test bit, bit count, AND, OR, XOR, NOT, and the double-word multiply, divide and remainder.
- **Floating-point decimal mode.** True decimal arithmetic with a ten-digit mantissa and two-digit exponent, as on the real machine, rather than binary floating point. Fixed and scientific display, EEX entry, √x and 1/x.
- **Programming.** Up to 203 lines of keystroke programs with labels, GTO and GSB (direct and through the index register), subroutines four deep, the eight conditional tests, flag and bit tests, DSZ and ISZ loops, and PSE. Programs can be edited, single-stepped and back-stepped.
- **Display.** A seven-segment LCD drawn from the dimensions on the display's engineering drawing, with windows and scrolling for long numbers, annunciators, and the `running` flash.
- **Storage.** The real machine's 203 bytes of shared memory: registers sized by the word size, the same memory re-sliced when the word size changes, a 68-bit index register, and program lines taking their space from the registers.
- **Continuous memory.** The calculator's state is saved between launches.

## Requirements

- macOS 15 or later
- Xcode 16 or later to build

## Building

Open `SN16C.xcodeproj` in Xcode and run the `SN16C` scheme.

From the command line:

```bash
xcodebuild -project SN16C.xcodeproj -scheme SN16C -derivedDataPath build build
```

```bash
xcodebuild -project SN16C.xcodeproj -scheme SN16C -derivedDataPath build test
```

The built app is `build/Build/Products/Debug/SN-16C.app`.

## Using it

Click the keys as you would press them. The gold `f` and blue `g` keys select the gold legend above a key and the blue legend on its front face.

Keys can be held down, and holding matters as it does on the real machine:

- SHOW, STATUS, MEM and the mantissa display stay up for as long as the key is held.
- In Run mode, SST, R/S and GSB with a label show the program line while held and act when released.
- In Program mode, SST and BST keep stepping through the program while held.

The window has no title bar:

- **Move it** by dragging the case.
- **Right-click** the case for About, Hide, Key Click, Size and Quit. Key Click gives each key press a click; it is off until you turn it on.
- **Resize it** from the View menu, or from Size in the right-click menu. Actual Size (Cmd-0) makes the calculator as wide on the screen as a real HP-16C is on the desk, 128 mm, going by the physical size the display reports. The other sizes run from 50% to 300% of that, and Larger (Cmd-+) and Smaller (Cmd--) step through them. A size is a physical one, so the calculator stays that size when it moves to a display with larger or smaller points. Sizes too large for the display are dimmed. The calculator starts at Actual Size.
- **Quit** with Cmd-Q or Cmd-W.
- **Turn it over** by clicking the `sn` badge to see the quick-reference label on the back. Click the back to turn it face up.

![The back of the SN-16C, with its quick-reference label](Screenshots/back.png)

### Keyboard

| Mac key | Calculator key |
|---|---|
| `0`–`9`, `A`–`F` | digit keys |
| Return | ENTER |
| Delete | BSP |
| `+` `-` `*` `/` | + − × ÷ |
| `.` | decimal point |

The keyboard is for entering numbers. Every other key is clicked, including the `f` and `g` prefix keys: the F key types the hexadecimal digit. A key held down on the keyboard behaves as it does when held with the mouse.

To show numbers as `1.234,50` rather than `1,234.50`, switch the calculator off, then hold ON down with the mouse, press `.` on the keyboard and keep it down, let go of ON, and let go of `.`. The same again switches back. This is the real machine's ON `.`, and like the real one it remembers the setting. To light every segment and annunciator, as the self-test does, do the same with `*` (Shift with 8, or the keypad's) in place of `.`; any key clears it.

![The SN-16C showing its self-test display, with every segment and annunciator lit](Screenshots/self-test.png)

## Checked against the real firmware

SN-16C's behaviour is compared with HP's original microcode, run on a processor
simulator kept outside this repository. Generated key sequences are fed to both, and
the display is compared position for position after every key: 54,600 sequences,
1,777,507 key presses in all.

| Area | Sequences |
|---|---|
| Integer arithmetic and bit operations | 15,900 |
| Floating Point mode | 13,500 |
| Conversions between integer and floating point | 8,000 |
| Program entry and editing | 6,200 |
| Running programs | 6,000 |
| Storage registers, flags and display functions | 5,000 |

The two agree on all but the cases listed below. Of these sequences, 3,204 are
recorded in `SN16CTests/Fixtures`, along with 1,551 more written by hand to cover
behaviour that was checked on a real HP-16C. A further 1,236, on stepping through a
program, the end of program memory, pending subroutine returns, tests keyed by hand,
the long forms such as STO f I, f and BSP after a half-keyed function, and a scrolled
display around a program, were compared with the simulated firmware only. All 5,991
are replayed on every test run, with no need for the firmware.

Stepping, subroutine returns, the last line of memory, calls nested too deep, tests
keyed by hand, half-keyed functions, errors in a program and keys picked at random
around a program were compared on 35,922 more sequences, 1,445,757 key presses. They
agree on all but the one case listed below.

Every worked example in the *HP-16C Computer Scientist Owner's Handbook* is a test as
well (`SN16CTests/OwnersHandbookTests.swift`), kept in the handbook's order: Parts I
and II, the error conditions in Appendix A and the two format-conversion programs in
Appendix D, pages 11 to 119. Each was keyed into the simulated firmware too. SN-16C
gives the displays the handbook prints, with one exception: page 45 prints
`11111111 b` where the firmware, and SN-16C, show `11111111 .b`, because flag 3 is
set at that point, so leading zeros are shown and the number runs off the left of the
display.

A key pressed while a program runs was compared separately, at 30 moments in each of
eight programs, with eleven things done next at each: resuming, stepping, GTO, GSB and
stopping a second time. All 2,611 cases that the simulated firmware finished agree,
and the two stop before the same program lines.

## Differences from the real machine

- **Speed.** Programs run far faster than on the original.
- **Leaving Floating Point mode.** The 32-bit mantissa this produces is correctly
  rounded. The real machine's is occasionally one off in the last bit, in roughly one
  conversion in a thousand, when the exact value falls very close to a rounding boundary.
  This is deliberate: SN-16C gives the correct result and will keep doing so.
- **g after GTO . and two digits.** With two digits of a line number keyed in, g and
  then a digit key (other than 4, 5 and 6) or GSB leaves the real machine with g lit
  and nothing done, and the key after that does something that depends on both keys.
  SN-16C runs the g function and abandons the GTO, as the real machine does when one
  digit or none has been keyed in.
- **ON.** The ON key blanks the display. Of the ON-key combinations, ON `.` is
  implemented, and ON `×` shows what the self-test ends on, every segment and annunciator
  lit, without testing anything; the others (memory reset, the keyboard test) are not.
- **Memory given back by a program.** When program lines are deleted, the registers that
  reappear are empty. On the real machine they hold whatever the program left there.

## Project layout

| Path | Contents |
|---|---|
| `SN16C/Calculator.swift` | The calculator engine: stack, integer arithmetic, bit operations, mode handling, display contents |
| `SN16C/Calculator+Program.swift` | Program memory, editing and execution |
| `SN16C/DecimalFloat.swift` | Ten-digit decimal floating point and its 56-bit register format |
| `SN16C/CalculatorModel.swift` | Saved state, the program run loop and timed displays |
| `SN16C/CalculatorView.swift` | The case, bezel, keyboard panel, badge and the flip to the back |
| `SN16C/KeyView.swift`, `KeyLayout.swift` | Key caps and their legends |
| `SN16C/LCDView.swift` | The seven-segment display |
| `SN16C/BackView.swift` | The label on the back |
| `SN16C/KeySound.swift` | The synthesised key click |
| `SN16C/FaceSize.swift` | The size setting: Actual Size from the display's physical size, and the Size menu |
| `SN16C/WindowShadow.swift`, `KeyableWindow.swift` | The borderless window's shadow, keeping it in place as it changes size, and letting it take key presses |
| `SN16CTests/` | Engine tests, including worked examples from the handbook |
| `SN16C/CheckForUpdatesView.swift` | The Check for Updates menu item, backed by Sparkle |
| `release.sh` | Builds, signs, notarizes and publishes a release |
| `build-release.sh` | Builds a signed copy for testing on another Mac without publishing |
| `packaging/` | The disk image background, volume icon renderer and release-notes stylesheet |
| `ReleaseNotes/` | One file of release notes per version |
| `Tools/make-icon.swift` | Regenerates the app icon |
| `Tools/make-screenshots.swift` | Regenerates the screenshots in this README |
| `Screenshots/` | The images used in this README |

## Acknowledgements

- The *HP-16C Computer Scientist Owner's Handbook*, the source for the calculator's behaviour.
- The Kinpo BF12A LCD engineering drawing, the source for the display's segment geometry.
- [Nonpareil Voyager Series](https://github.com/telemarksoftware/nonpareil-voyager-series) by Mark H. Shin, studied as a visual reference for how a Voyager calculator can be rendered on screen. No code or artwork from that project is used here; everything in SN-16C is drawn in code.

Built with admiration and care by softwarenerd using AI.

## License

Licensed under either of:

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or
  <http://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or
  <http://opensource.org/licenses/MIT>)

at your option.

### Contributing to SN-16C

Unless you explicitly state otherwise, any contribution intentionally submitted for inclusion in the work by you, as defined in the Apache-2.0 license, shall be dual licensed as above, without any additional terms or conditions.
