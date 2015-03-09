# Part 1: PC Bootstrap
## Getting Started with x86 assembly

>Exercise 1. Familiarize yourself with the assembly language materials available on the 6.828 reference page. You don't have to read them now, but you'll almost certainly want to refer to some of this material when reading and writing x86 assembly.
>
>We do recommend reading the section "The Syntax" in Brennan's Guide to Inline Assembly. It gives a good (and quite brief) description of the AT&T assembly syntax we'll be using with the GNU assembler in JOS.

I have already learned that in Introduction to Computer System and Computer Organisation class.

## Simulating the x86

I have been trying to set up the simulation environment on my MacBook Pro. I refer to [MIT 6.828 tools page](http://pdos.csail.mit.edu/6.828/2014/tools.html) to set up my environment. But this web page guide us to use the "evil" `make install` which might cause conflicts with other package manager. I prefer to use [Homebrew](https://github.com/Homebrew/homebrew) as my default package manager. I have wrote the script to install `binutils` using Homebrew. Build the `gcc` is a greater challenge. Luckily [Leedy](https://github.com/liudangyi) have provide me [his solution](https://github.com/liudangyi/homebrew-i386-jos-elf-gcc).

## The PC's Physical Address Space

### The ROM BIOS

Note: I have to use `i386-jos-elf-gdb` in order to correctly load `.gdbinit` file. I'm confused why `gdb` under a Linux distribution can directly load symbol from "i386-os-elf". Maybe it is because that Linux binary is also organised in ELF?

>Exercise 2. Use GDB's si (Step Instruction) command to trace into the ROM BIOS for a few more instructions, and try to guess what it might be doing. You might want to look at Phil Storrs I/O Ports Description, as well as other materials on the 6.828 reference materials page. No need to figure out all the details - just the general idea of what the BIOS is doing first.

TODO: Read it later

# Part 2: The Boot Loader

When I want to use the `disassemble` command to dig into the assembly code inside bios code, I found that `gdb` cannot disassemble the code with a output "`No function contains program counter for selected frame.`". I found that I must specify the address range of the code I want to disassemble. So I came up with this command `disas /r ((($cs)<<4)+$eip), ((($cs)<<4)+$eip)+0xF` which effectively calculate current code address and disassemble the following 16 bytes of code.

>Exercise 3. Take a look at the lab tools guide, especially the section on GDB commands. Even if you're familiar with GDB, this includes some esoteric GDB commands that are useful for OS work.

>Set a breakpoint at address 0x7c00, which is where the boot sector will be loaded. Continue execution until that breakpoint. Trace through the code in boot/boot.S, using the source code and the disassembly file obj/boot/boot.asm to keep track of where you are. Also use the x/i command in GDB to disassemble sequences of instructions in the boot loader, and compare the original boot loader source code with both the disassembly in obj/boot/boot.asm and GDB.

>Trace into bootmain() in boot/main.c, and then into readsect(). Identify the exact assembly instructions that correspond to each of the statements in readsect(). Trace through the rest of readsect() and back out into bootmain(), and identify the begin and end of the for loop that reads the remaining sectors of the kernel from the disk. Find out what code will run when the loop is finished, set a breakpoint there, and continue to that breakpoint. Then step through the remainder of the boot loader.


