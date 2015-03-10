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

Questions:

* At what point does the processor start executing 32-bit code? What exactly causes the switch from 16- to 32-bit mode?

``` Assembly
  .code16                     # Assemble for 16-bit mode

  ...
  ...
  
  # Switch from real to protected mode, using a bootstrap GDT
  # and segment translation that makes virtual addresses 
  # identical to their physical addresses, so that the 
  # effective memory map does not change during the switch.
  lgdt    gdtdesc
  movl    %cr0, %eax
  orl     $CR0_PE_ON, %eax               # this code select protected mode (32-bit mode) for processor
  movl    %eax, %cr0
  
  # Jump to next instruction, but in 32-bit code segment.
  # Switches processor into 32-bit mode.
  ljmp    $PROT_MODE_CSEG, $protcseg     # jump to actual 32-bit code

  .code32                     # Assemble for 32-bit mode

  ...
  ...
```

The `orl     $CR0_PE_ON, %eax` caused the OS to switch from 16-bit real mode to 32-bit protected mode. The `ljmp    $PROT_MODE_CSEG, $protcseg` caused the instruction pointer actually points to a 32-bit code segment.

* What is the last instruction of the boot loader executed, and what is the first instruction of the kernel it just loaded?

``` C
	// call the entry point from the ELF header
	// note: does not return!
	((void (*)(void)) (ELFHDR->e_entry))(); //Last code of boot loader
```

Then the `%eip` jumps to `*0x10018` where the first line of kernel is run by CPU. 

The first line of kernel code is located in `lab/kern/entry.S`.

``` Assembly
	# Load the physical address of entry_pgdir into cr3.  entry_pgdir
	# is defined in entrypgdir.c.
	movl	$(RELOC(entry_pgdir)), %eax
	movl	%eax, %cr3
```

* Where is the first instruction of the kernel?

I looked at the compiled boot loader and find the following line is corresponding to the last line of boot loader.

```Assembly
	// call the entry point from the ELF header
	// note: does not return!
	((void (*)(void)) (ELFHDR->e_entry))();
    7d63:	ff 15 18 00 01 00    	call   *0x10018
```

By debugging the kernel, I found the pointer in memory location `0x10018` is actually pointed to `0x10000c`, where the entry tag is located in `/lab/kern/boot.S`.

```Assembly
.globl entry
entry:
	movw	$0x1234,0x472			# warm boot

	# We haven't set up virtual memory yet, so we're running from
	# the physical address the boot loader loaded the kernel at: 1MB
	# (plus a few bytes).  However, the C code is linked to run at
	# KERNBASE+1MB.  Hence, we set up a trivial page directory that
	# translates virtual addresses [KERNBASE, KERNBASE+4MB) to
	# physical addresses [0, 4MB).  This 4MB region will be
	# sufficient until we set up our real page table in mem_init
	# in lab 2.

	# Load the physical address of entry_pgdir into cr3.  entry_pgdir
	# is defined in entrypgdir.c.
	movl	$(RELOC(entry_pgdir)), %eax
	movl	%eax, %cr3
	# Turn on paging.
	movl	%cr0, %eax
	orl	$(CR0_PE|CR0_PG|CR0_WP), %eax
	movl	%eax, %cr0
```

It seems that it is about memory paging.

* How does the boot loader decide how many sectors it must read in order to fetch the entire kernel from disk? Where does it find this information?

The following code reads ELF sectors in to memory:

```C
	struct Proghdr *ph, *eph;

	// read 1st page off disk
	readseg((uint32_t) ELFHDR, SECTSIZE*8, 0);                       //Load the first page which include the ELF Header and Program Header Table.

	// is this a valid ELF?
	if (ELFHDR->e_magic != ELF_MAGIC)                                //Make sure that it is an ELF file.
		goto bad;

	// load each program segment (ignores ph flags)
	ph = (struct Proghdr *) ((uint8_t *) ELFHDR + ELFHDR->e_phoff);  //The first segment
	eph = ph + ELFHDR->e_phnum;                                      //The end of segment
	for (; ph < eph; ph++)                                           //Loop through all the segment and load them into proper location of memory
		// p_pa is the load address of this segment (as well
		// as the physical address)
		readseg(ph->p_pa, ph->p_memsz, ph->p_offset);
```

As stated in the comment in the code, the last few lines of boot loader load every segment of the kernel into the memory:
1. The boot loader load the first page of kernel ELF file into the memory.
2. The boot loader reads the start and end address of program header table.
3. The boot loader loop through each entry of program header table to load each segment of kernel into memory.

As a result, as long as the ELF header and program header table of the kernel ELF file can fits into one page. The boot loader can load every segment of kernel into memory.

## Loading the Kernel

> Exercise 4. Read about programming with pointers in C. The best reference for the C language is The C Programming Language by Brian Kernighan and Dennis Ritchie (known as 'K&R'). We recommend that students purchase this book (here is an Amazon Link) or find one of MIT's 7 copies.

> Read 5.1 (Pointers and Addresses) through 5.5 (Character Pointers and Functions) in K&R. Then download the code for pointers.c, run it, and make sure you understand where all of the printed values come from. In particular, make sure you understand where the pointer addresses in lines 1 and 6 come from, how all the values in lines 2 through 4 get there, and why the values printed in line 5 are seemingly corrupted.

> There are other references on pointers in C (e.g., A tutorial by Ted Jensen that cites K&R heavily), though not as strongly recommended.

> Warning: Unless you are already thoroughly versed in C, do not skip or even skim this reading exercise. If you do not really understand pointers in C, you will suffer untold pain and misery in subsequent labs, and then eventually come to understand them the hard way. Trust us; you don't want to find out what "the hard way" is.

I believe this is already covered in Introduction to Computing class.

> Exercise 5. Trace through the first few instructions of the boot loader again and identify the first instruction that would "break" or otherwise do the wrong thing if you were to get the boot loader's link address wrong. Then change the link address in boot/Makefrag to something wrong, run make clean, recompile the lab with make, and trace into the boot loader again to see what happens. Don't forget to change the link address back and make clean again afterward!

Done. In my situation I change the address `0x7C00` to `0x7C01` and the emulator stuck into a infinite loop 😝.

<!-- possible explaination -->

> Exercise 6. We can examine memory using GDB's x command. The GDB manual has full details, but for now, it is enough to know that the command x/Nx ADDR prints N words of memory at ADDR. (Note that both 'x's in the command are lowercase.) Warning: The size of a word is not a universal standard. In GNU assembly, a word is two bytes (the 'w' in xorw, which stands for word, means 2 bytes).

> Reset the machine (exit QEMU/GDB and start them again). Examine the 8 words of memory at 0x00100000 at the point the BIOS enters the boot loader, and then again at the point the boot loader enters the kernel. Why are they different? What is there at the second breakpoint? (You do not really need to use QEMU to answer this question. Just think.)

<!-- do it later -->

# Part 3: The Kernel

## Using virtual memory to work around position dependence

> Exercise 7. Use QEMU and GDB to trace into the JOS kernel and stop at the movl %eax, %cr0. Examine memory at 0x00100000 and at 0xf0100000. Now, single step over that instruction using the stepi GDB command. Again, examine memory at 0x00100000 and at 0xf0100000. Make sure you understand what just happened.

> What is the first instruction after the new mapping is established that would fail to work properly if the mapping weren't in place? Comment out the movl %eax, %cr0 in kern/entry.S, trace into it, and see if you were right.

<!-- do it later -->

## Formatted Printing to the Console

> **Exercise 8**

> We have omitted a small fragment of code - the code necessary to print octal numbers using patterns of the form "%o". Find and fill in this code fragment.
>
> Be able to answer the following questions:
>
> 1.  Explain the interface between `printf.c` and `console.c`. Specifically, what function does `console.c` export? How is this function used by `printf.c`?
> 2.  Explain the following from `console.c`:
>
>     ```lang-c
>     if (crt_pos >= CRT_SIZE) {
>        int i;
>        memcpy(crt_buf, crt_buf + CRT_COLS, (CRT_SIZE - CRT_COLS) * sizeof(uint16_t));
>        for (i = CRT_SIZE - CRT_COLS; i < CRT_SIZE; i++)
>            crt_buf[i] = 0x0700 | ' ';
>        crt_pos -= CRT_COLS;
>     }
>     ```
>
> 3.  For the following questions you might wish to consult the notes for Lecture 1. These notes cover GCC's calling convention on the x86.
>
>     Trace the execution of the following code step-by-step:
>
>     ```lang-c
>     int x = 1, y = 3, z = 4;
>     cprintf("x %d, y %x, z %d\n", x, y, z);
>     ```
>
>     1.  In the call to `cprintf()`, to what does `fmt` point? To what does `ap` point?
>
>     2.  List (in order of execution) each call to `cons_putc`, `va_arg`, and `vcprintf`. For `cons_putc`, list its argument as well. For `va_arg`, list what `ap` points to before and after the call.  For `vcprintf` list the values of its two arguments.
>
> 4.  Run the following code.
>
>     ```lang-c
>     unsigned int i = 0x00646c72;
>     cprintf("H%x Wo%s", 57616, &i);
>     ```
>
>     What is the output? Explain how this output is arrived at in the step-by-step manner of the previous exercise. [Here's an ASCII table](http://web.cs.mun.ca/~michael/c/ascii-table.html) that maps bytes to characters.
>
>     The output depends on that fact that the x86 is little-endian. If the x86 were instead big-endian what would you set `i` to in order to yield the same output? Would you need to change `57616` to a different value?
>
>     [Here's a description of little- and big-endian](http://www.webopedia.com/TERM/b/big_endian.html) and [a more whimsical description](http://www.networksorcery.com/enp/ien/ien137.txt).
>
> 5.  In the following code, what is going to be printed after `y=`? (note: the answer is not a specific value.) Why does this happen?
>
>     ```lang-c
>     cprintf("x=%d y=%d", 3);
>     ```
>
> 6.  Let's say that GCC changed its calling convention so that it pushed arguments on the stack in declaration order, so that the last argument is pushed last. How would you have to change `cprintf` or its interface so that it would still be possible to pass it a variable number of arguments?


> Challenge

> Enhance the console to allow text to be printed in different colors. The traditional way to do this is to make it interpret ANSI escape sequences embedded in the text strings printed to the console, but you may use any mechanism you like. There is plenty of information on the 6.828 reference page and elsewhere on the web on programming the VGA display hardware. If you're feeling really adventurous, you could try switching the VGA hardware into a graphics mode and making the console draw text onto the graphical frame buffer.

## The Stack

In the final exercise of this lab, we will explore in more detail the way the C language uses the stack on the x86, and in the process write a useful new kernel monitor function that prints a *backtrace* of the stack: a list of the saved Instruction Pointer (IP) values from the nested `call` instructions that led to the current point of execution.

> **Exercise 9**

> Determine where the kernel initializes its stack, and exactly where in memory its stack is located. How does the kernel reserve space for its stack? And at which "end" of this reserved area is the stack pointer initialized to point to?

> **Exercise 10**

> To become familiar with the C calling conventions on the x86, find the address of the `test_backtrace` function in `obj/kern/kernel.asm`, set a breakpoint there, and examine what happens each time it gets called after the kernel starts. How many 32-bit words does each recursive nesting level of `test_backtrace` push on the stack, and what are those words?

> **Exercise 11**

> Implement the backtrace function as specified above. Use the same format as in the example, since otherwise the grading script will be confused. When you think you have it working right, run make grade to see if its output conforms to what our grading script expects, and fix it if it doesn't. *After* you have handed in your Lab 1 code, you are welcome to change the output format of the backtrace function any way you like.

> **Exercise 12**

> Modify your stack backtrace function to display, for each `eip`, the function name, source file name, and line number corresponding to that `eip`.

