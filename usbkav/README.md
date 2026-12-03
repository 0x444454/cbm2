# CBM-II (B128/B256) USB Keyboard Adapter with Video display

This is a superset/expansion of [USBKA](https://github.com/0x444454/cbm2/tree/main/usbka).  
It is simply a USBKA plus a cheap Arduino shield adding touch-screen and SD functionality, but this is all is needed to implement new interesting features !  

With **USBKAV**, you can:
- Connect a **USB keyboard** (same as [USBKA](https://github.com/0x444454/cbm2/tree/main/usbka)).  
- and/or use the **LCD touch-screen** as a keyboard, showing PETSCII characters depending on the modifier key.  No USB keyboard required (but stylus or small fingers recommended ;-).  
- and/or **fast upload** programs/binaries and execute them automatically.  
- and/or play C64 **SID tunes** on SD card injecting them wrapped into a [SID player](https://github.com/0x444454/cbm2/tree/main/sidplayer).

All of the above through the sole keyboard interface.  

**NOTE: This is for High-Profile machines (separate keyboard).**  However, it can be adapted for Low-Profile machines.  
The current prototype is using a breadboard, as the PCB is work in progress.  

![keyboard](media/usbkav_keyboard.png) ![browser](media/usbkav_browser.png) ![upload](media/usbkav_upload.png)
*Screenshots from the LCD touch-screen*

![overall](media/usbkav_overall.jpg)
*The current prototype*

## Ingredients

| **Quantity** | **Item** | **Notes** |
|:---|---|---|
| 1 | [USBKA](https://github.com/0x444454/cbm2/tree/main/usbka) | The original USBKA device. |
| 1 | [ELEGOO 2.8-Inch TFT Touch Screen with SD Card Slot](https://wiki.elegoo.com/en/oshw-parts-%26-accessories/screen-intruduction) | Get the version for Arduino R3 (works with Mega). |
| 1 (optional) | [Kernal ROM version 04u](release/901244-04u-Kernal.bin) | I flash it on a [OneROM](https://onerom.org) _Fire 24_. |
| 1 (optional) | MicroSD card formatted as FAT32 | Only needed for CBM-II file upload. |

You'll also need some files on your SD card if you want to test uploads.  
You can use `.PRG`, `.SID`, and `.CBM2` files. For example, you can try with this game: [**_Rogue_**](https://github.com/0x444454/cbm2/tree/main/rogue), using this [CBM2](https://github.com/0x444454/cbm2/blob/main/rogue/release/rogue_b128.cbm2)  file.

## Kernal ROM version 04u (optional step)

Installing Kernal 04u is *not* required, so if you want to keep your original ROM you can skip this chapter, but read the benefit first.  

**Q.** What is the benefit of Kernal 04u ?  
**A.** If you want to upload files from USBKAV, this will save you several seconds after a cold-boot, as the CBM-II receiver program will be already present.  

**Q.** Why should I wait several seconds after a cold-boot when I upload files from SD card if I don't use the custom Kernal ?  
**A.** Because USBKAV is interfaced only via the keyboard connector. &nbsp; So we need to type-in and run the receiver program (KBLOAD) that "hijacks" the keyboard-handler chip and implements the transfer. USBKAV can type much faster than a human, but  it requires several seconds to get the receiver code installed. Instead, the optional custom Kernal 04u installs the receiver after every reset in a safe SRAM area, so it's already there.  

**Q.** Can I still upload files from USBKAV using the original Kernal ?  
**A.** Yes, but the first upload after a cold-boot will take several seconds more to upload the receiver program.  

**Q.** Does Kernal 04u affect compatibility with other software/hardware ?  
**A.** No. But bugs happen, so I would not use it for mission critical tasks, like sending men to the moon on a CBM-II controlled spaceship.   

**Q.** I do not want to desolder chips, so no chance for me ?  
**A.** The [very few] motherboards I have seen all had sockets for ROMs (this is telling how confident Commodore was with their firmware :-), so you **should not** have to desolder anything.  Just flash the firmware on a OneROM with 24 pins, gently remove (and keep) the original Kernal ROM chip, and replace it with the OneROM.  

**Q.** OneROM ? Can I use a classic EPROM ?  
**A.** Sure. But please note the Kernal uses 2364 (24-pin) chips, so an EPROM will need a 28-pin to 24-pin adapter.  


Recap: Kernal 04u is a modified version of the original Kernal 04b so that USBKAV can upload files almost immediately, without the need to wait several seconds to upload the receiver program after a cold-boot.  
It is made to be 100% compatible with the original 04b Kernal.

**How to install:**  
- Download the [Kernal 04u](release/901244-04u-Kernal.bin) image.  
- Flash it on a 24-pin "2364" compatible Flash ROM like the [OneROM](https://onerom.org) _Fire 24_. You can also burn it on a 27C64 EPROM, but you'll need a 28-pin to 24-pin adapter.  
- Replace the original ROM in U17, which is unfortunately unlabeled (**mystery socket**) on the motherboard. **You may enjoy solving the mystery yourself**, or &nbsp;&nbsp; **!!!\*\*spoiler\*\* !!!** &nbsp;&nbsp; just check the picture below to find its location ;-).   

![overall](media/kernal_rom.jpg)
_OneROM Fire 24 with Kernal 04u. The USB-C cable is only for programming, no worries :) ._  

## Connecting USBKAV to CBM-II

Same as [USBKA](https://github.com/0x444454/cbm2/tree/main/usbka).  
After all, this is just a USBKA plus an Arduino shield (and different firmware).  

## CBM-II to AT-keyboard mapping

Same as [USBKA](https://github.com/0x444454/cbm2/blob/main/usbka/README.md#cbm-ii-to-at-keyboard-mapping).

## Troubleshooting

See the [USBKA](https://github.com/0x444454/cbm2/tree/main/usbka) project for any issue related with keyboard input.  
Make sure the virtual keyboard (touch screen) is working before testing other functions.  

- Problem: Something weird is happening. &nbsp; Solution: Power-cycle the machine and try again. &nbsp; **No cliché, I'm serious.** &nbsp; Some programs (including mine) mess up the system, and a simple reset does not seem to restore the system at power-on conditions (this is not a C64).  &nbsp; Only then, if you still have problems, proceed with the following items.
- Problem: USB keyboard is working, but the LCD screen is blank. &nbsp; Solution: You need to install the USBKA**V** Arduino firmware. The simpler USBKA firmware (notice the missing **V**) won't enable the extra functionalities.  
- Problem: Loading a BASIC program gives "Syntax Error ?" after `RUN`. &nbsp; Solution: Some previously run low-level app/game may have corrupted BASIC areas (happens also after playing some C64 SID tunes). A soft-reset is not enough. Power-cycle the machine.  If you still have problems, that PRG may not be a BASIC program.  
- Problem: The upload file browser finds no files in the SD card. &nbsp; Solution: Make sure your card is inserted correctly and formatted as FAT32. Try reformatting the card as FAT32 on a PC. I have not tested cards bigger than 32 GB.  
- Problem: SID player issues. &nbsp; Solution: Check the [CBM II SID player project](https://github.com/0x444454/cbm2/tree/main/sidplayer).
- Problem: Uploading a file causes weird characters to be typed on screen. &nbsp; Solution: This is normal. &nbsp; USBKAV automatically types-in **abbreviated** BASIC commands to activate the file transfer routines.  If you are using the original ROM, the first upload after a cold-start will require USBKAV to type-in the entire receiver program. USBKAV can type much faster than a human, but it still requires several seconds. **IMPORTANT:** Kernal 04u embeds the receiver so it does not have to be typed-in after a cold-start (but you'll see very few weird chars being typed anyway).  
- Problem: Sometimes USBKAV tries to type-in the receiver program even using Kernal 04u. &nbsp; Solution: Soft-reset the machine and try uploading again.  

## But why ?

**Q.** Why not just use floppy disks ?  
**A.** The main reason is my CBM-II machine is just the motherboard, as I could never find one (for a decent price). **Besides, it's cool**, and SD cards are a much more convenient/reliable media than floppy disks (and I don't have a floppy drive :-).  

**Q.** I get `.PRG` and `.SID`, but why creating a new CBM2 file format ?  
**A.** The CBM2 file format supports a single file for seamless loading of software spanning multiple banks. &nbsp; Seemed essential to me. &nbsp;  And specs are trivial (see next).  

## How to create CBM2 files or implement USBKAV transfer protocol

Check the **USBKAV** Transfer protocol [specs](https://github.com/0x444454/cbm2/blob/main/usbkav/docs/USBKAV_transfer_protocol.md).  
Please open an [issue](https://github.com/0x444454/cbm2/issues) if you have any problems.  

## References

**USBKA** hardware references [USBKA](https://github.com/0x444454/cbm2/tree/main/usbka/README.md#references)  
**ELEGOO 2.8-Inch TFT Touch Screen with SD Card Slot** [Wiki](https://wiki.elegoo.com/en/oshw-parts-%26-accessories/screen-intruduction)  
**OneROM** [GitHub project](https://github.com/piersfinlayson/one-rom)  
**USBKAV** Transfer protocol [specs](https://github.com/0x444454/cbm2/blob/main/usbkav/docs/USBKAV_transfer_protocol.md)  

# LICENSE

Creative Commons, CC BY

https://creativecommons.org/licenses/by/4.0/deed.en

Please add a link to this github project.
