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

Before the boot loader loads, the memory `0x100000` is empty (`00 00 00 00 00 00 00 00`). Just before the boot loader calls the kernel entry function, the memory `0x100000` is filled with data in kernel (`02 b0 ad 1b 00 00 00 00`).

This different is caused by the boot loader loads data from the kernel ELF file according to its ELF header. According to the linker script for kernel (`/lab/kern/kernel.ld`):

```Makefile
	.text : AT(0x100000) {
		*(.text .stub .text.* .gnu.linkonce.t.*)
	}
```

The `.text` (code) segment is set to be load at location `0x100000`.

# Part 3: The Kernel

## Using virtual memory to work around position dependence

> Exercise 7. Use QEMU and GDB to trace into the JOS kernel and stop at the `movl %eax, %cr0`. Examine memory at 0x00100000 and at 0xf0100000. Now, single step over that instruction using the stepi GDB command. Again, examine memory at 0x00100000 and at 0xf0100000. Make sure you understand what just happened.

Before the code executed, the `0x00100000` points to the beginning of the kernel while `0xf0100000` points to blank address. After that, the address `0xf0100000` and `0x00100000` are both pointed to the same location in kernel code with physical address of `0x00100000`.

The `movl %eax, %cr0` load new `%cr0` which enable paging with page table at `entry_pgdir`. After that all memory address is interpreted as virtual address. According to `/lab/kern/entrypgdir.c` both `[0, 4MB)` and `[KERNBASE, KERNBASE+4MB)` in virtual address are mapped to `[0, 4MB)` in physical address.

> What is the first instruction after the new mapping is established that would fail to work properly if the mapping weren't in place? Comment out the movl %eax, %cr0 in kern/entry.S, trace into it, and see if you were right.

I assume that it would be `movl	$0x0,%ebp`. This is the line is just below the following code:

```Assembly
	# Now paging is enabled, but we're still running at a low EIP
	# (why is this okay?).  Jump up above KERNBASE before entering
	# C code.
	mov	$relocated, %eax
	jmp	*%eax
```

These code change `%eip` from low address to proper virtual address for kernel. Because we have stop the switching process, the CPU would still look at the physial memory address `$eip`, which will results in wrong results.

## Formatted Printing to the Console

> **Exercise 8**

> We have omitted a small fragment of code - the code necessary to print octal numbers using patterns of the form "%o". Find and fill in this code fragment.

```Diff
diff --git a/lib/printfmt.c b/lib/printfmt.c
index b1de635..28e01c9 100644
--- a/lib/printfmt.c
+++ b/lib/printfmt.c
@@ -205,9 +205,11 @@ vprintfmt(void (*putch)(int, void*), void *putdat, const char *fmt, va_list ap)
 
                // (unsigned) octal
                case 'o':
-                       num = getuint(&ap, lflag);
-                       base = 8;
-                       goto number;
+                       // Replace this with your code.
+                       putch('X', putdat);
+                       putch('X', putdat);
+                       putch('X', putdat);
+                       break;
 
                // pointer
                case 'p':
```

>
> Be able to answer the following questions:
>
> 1.  Explain the interface between `printf.c` and `console.c`. Specifically, what function does `console.c` export? How is this function used by `printf.c`?

The `console.c` handles the hardware part and printf handles the formatting part of string printing. The interface between them is `cputchar(int)` who is used in `printf.c` and implemented in `console.c`. They are bridged by header file `inc/stdio.h`.

> 2.  Explain the following from `console.c`:
>
>     ```C
>     if (crt_pos >= CRT_SIZE) {
>        int i;
>        memcpy(crt_buf, crt_buf + CRT_COLS, (CRT_SIZE - CRT_COLS) * sizeof(uint16_t));
>        for (i = CRT_SIZE - CRT_COLS; i < CRT_SIZE; i++)
>            crt_buf[i] = 0x0700 | ' ';
>        crt_pos -= CRT_COLS;
>     }
>     ```
>

These code is used to handle the situation that the screen is filled with characters. When `crt_pos` exceeds `CRT_SIZE`, this code move all but the first line on screen forward one line and fill the last line with blank character.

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
`fmt` points to the formatting string, while `ap` points to the pointer of the first element in the list, namely `x`.

>     2.  List (in order of execution) each call to `cons_putc`, `va_arg`, and `vcprintf`. For `cons_putc`, list its argument as well. For `va_arg`, list what `ap` points to before and after the call.  For `vcprintf` list the values of its two arguments.
>

1. `int cprintf("x %d, y %x, z %d\n", x, y, z);`
2. `cprintf` calls `int vcprintf(const char *fmt, va_list ap);` `fmt` points to `"x %d, y %x, z %d\n"` and ap points to the pointer of `x`.
3. `vcprintf` calls `void vprintfmt(void (*putch)(int, void*), void *putdat, const char *fmt, va_list ap);` `putch` points to the function `putch`; `putdat` equals `0`; fmt and ap is the same as above. 
4. vprintfmt calls `pitch(int)` to print each character.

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

The output is `He110 World`.

> 5.  In the following code, what is going to be printed after `y=`? (note: the answer is not a specific value.) Why does this happen?
>
>     ```lang-c
>     cprintf("x=%d y=%d", 3);
>     ```
>
`y` is printed as `267380146`. This is because that the length of `va_list` is one and `cprintf` tries access the second element and take it as a pointer. As a result it points to a random parts of memory and print it out.

> 6.  Let's say that GCC changed its calling convention so that it pushed arguments on the stack in declaration order, so that the last argument is pushed last. How would you have to change `cprintf` or its interface so that it would still be possible to pass it a variable number of arguments?

This function can just list variable in a reverse order.

> Challenge

> Enhance the console to allow text to be printed in different colors. The traditional way to do this is to make it interpret ANSI escape sequences embedded in the text strings printed to the console, but you may use any mechanism you like. There is plenty of information on the 6.828 reference page and elsewhere on the web on programming the VGA display hardware. If you're feeling really adventurous, you could try switching the VGA hardware into a graphics mode and making the console draw text onto the graphical frame buffer.

I have implemented full ANSI fore/background color support. I refer to FFmpeg's ASCII/ANSI art decoder to convert ANSI color index to CGA color index. I implemented a finite state machine to recognize ANSI code and extract the color code. I place the recognition logic in `putch` function to provide same behaviour as current `printf` in standard c library (`printf` does not require ANSI code to be placed in format string, ANSI code in literal string being passed into `printf` can also function properly). Notably, my implementation support to display color character in both native console (serial port) and CGA interface.

The running result is shown below:

[[images/colorful_console.png]]

Here is the patch:

```Diff
diff --git a/kern/console.c b/kern/console.c
index d1deda6..ba97f52 100644
--- a/kern/console.c
+++ b/kern/console.c
@@ -129,6 +129,14 @@ static unsigned addr_6845;
 static uint16_t *crt_buf;
 static uint16_t crt_pos;
 
+extern char ansi_fmt_buffer[100];
+extern uint16_t ansi_fmt_ptr;
+
+extern uint16_t foreground_color;
+extern uint16_t background_color;
+
+extern ansi_state state;
+
 static void
 cga_init(void)
 {
@@ -155,16 +163,20 @@ cga_init(void)
 
 	crt_buf = (uint16_t*) cp;
 	crt_pos = pos;
-}
 
+	ansi_fmt_ptr = 0;
 
+	foreground_color = 7;
+	background_color = 0;
+
+	state = NORMAL;
+}
 
 static void
 cga_putc(int c)
 {
-	// if no attribute given, then use black on white
-	if (!(c & ~0xFF))
-		c |= 0x0700;
+
+	c = (((c&0xff)|foreground_color<<8)|background_color<<12);
 
 	switch (c & 0xff) {
 	case '\b':
diff --git a/kern/console.h b/kern/console.h
index 3668626..1a6e0e4 100644
--- a/kern/console.h
+++ b/kern/console.h
@@ -23,4 +23,6 @@ int cons_getc(void);
 void kbd_intr(void); // irq 1
 void serial_intr(void); // irq 4
 
+typedef enum {NORMAL, START, ESCAPING, OVERFLOW} ansi_state;
+
 #endif /* _CONSOLE_H_ */
diff --git a/kern/monitor.c b/kern/monitor.c
index 7bbc4b9..ffcc940 100644
--- a/kern/monitor.c
+++ b/kern/monitor.c
@@ -138,7 +138,7 @@ monitor(struct Trapframe *tf)
 {
 	char *buf;
 
-	cprintf("Welcome to the JOS kernel monitor!\n");
+	cprintf("\x1B]31;32;33;42mWelcome to the JOS kernel monitor!\n");
 	cprintf("Type 'help' for a list of commands.\n");
 
 
diff --git a/kern/printf.c b/kern/printf.c
index 6932ca5..c4a8ad1 100644
--- a/kern/printf.c
+++ b/kern/printf.c
@@ -4,13 +4,122 @@
 #include <inc/types.h>
 #include <inc/stdio.h>
 #include <inc/stdarg.h>
+#include <kern/console.h>
 
+char ansi_fmt_buffer[100];
+uint16_t ansi_fmt_ptr = 0;
+
+uint16_t foreground_color = 7;
+uint16_t background_color = 0;
+
+/** map ansi color index to cga palette index */
+static const uint8_t ansi_to_cga[16] = {
+	0, 4, 2, 6, 1, 5, 3, 7, 8, 12, 10, 14, 9, 13, 11, 15
+};
+
+ansi_state state = NORMAL;
+
+bool 
+is_char(int ch)
+{
+	return (ch>=0x41&&ch<=0x5A)||(ch>=0x61&&ch<=0x7A);
+}
+
+bool 
+is_digit(int ch)
+{
+	return (ch>=0x30&&ch<=0x39);
+}
+
+int 
+parse_int(char* start, char* end){
+	int result = 0;
+	for (start; start < end; ++start)
+	{
+		if(is_digit(*start)) {
+			result *= 10;
+			result += *start-0x30;
+		}
+	}
+	return result;
+}
+
+void
+apply_ansi_color(int color_idx)
+{
+	if(color_idx>=30 && color_idx<40) {
+		foreground_color = ansi_to_cga[color_idx-30];
+	}
+	else if(color_idx>=40 && color_idx<50){
+		background_color = ansi_to_cga[color_idx-40];
+	}
+	return;
+}
+
+void
+apply_ansi_control(char * control_string, char command)
+{
+	char* back = control_string;
+	if(command == 'm') {
+		for (back; *back; ++back)
+		{
+			if(*back == ';'){
+				apply_ansi_color(parse_int(control_string, back));
+				control_string = back+1;
+			}
+		}
+		if(control_string<back) {
+			apply_ansi_color(parse_int(control_string, back));
+		}
+	}
+	return;
+}
 
 static void
 putch(int ch, int *cnt)
 {
-	cputchar(ch);
 	*cnt++;
+	switch(state){
+		case NORMAL:
+		{
+			if( ch == '\x1B' ) {
+				state = START;
+			}
+			else {
+				cputchar(ch);
+			}
+			break;
+		}
+		case START:{
+			if(ch == ']'){
+				state = ESCAPING;
+			}else{
+				cputchar('\x1B');
+				cputchar(ch);
+			}
+		}
+		case ESCAPING:
+		{
+			if(is_char(ch)) {
+				ansi_fmt_buffer[ansi_fmt_ptr] = '\0';
+				apply_ansi_control(ansi_fmt_buffer, ch);
+				ansi_fmt_ptr = 0;
+				state = NORMAL;
+			}else if(ansi_fmt_ptr == 99){
+				state = OVERFLOW;
+			}else{
+				ansi_fmt_buffer[ansi_fmt_ptr] = ch;
+				ansi_fmt_ptr++;
+				state = ESCAPING;
+			}
+		}
+		case OVERFLOW:
+		{
+			if(is_char(ch)) {
+				state = NORMAL;
+			}
+		}
+	}
 }
 
 int
```

## The Stack

In the final exercise of this lab, we will explore in more detail the way the C language uses the stack on the x86, and in the process write a useful new kernel monitor function that prints a *backtrace* of the stack: a list of the saved Instruction Pointer (IP) values from the nested `call` instructions that led to the current point of execution.

> **Exercise 9**

> Determine where the kernel initializes its stack, and exactly where in memory its stack is located. How does the kernel reserve space for its stack? And at which "end" of this reserved area is the stack pointer initialized to point to?

The kernel initializes its stack in the following code

``` Assembly
	# Clear the frame pointer register (EBP)
	# so that once we get into debugging C code,
	# stack backtraces will be terminated properly.
	movl	$0x0,%ebp			# nuke frame pointer

	# Set the stack pointer
	movl	$(bootstacktop),%esp
```

The `%esp` is set to `$(bootstacktop)`.

<!-- I'm so tired... -->

> **Exercise 10**

> To become familiar with the C calling conventions on the x86, find the address of the `test_backtrace` function in `obj/kern/kernel.asm`, set a breakpoint there, and examine what happens each time it gets called after the kernel starts. How many 32-bit words does each recursive nesting level of `test_backtrace` push on the stack, and what are those words?

The assembly code is shows as follows:

```Assembly
// Test the stack backtrace function (lab 1 only)
void
test_backtrace(int x)
{
f0100040:	55                   	push   %ebp                  #4  byte
f0100041:	89 e5                	mov    %esp,%ebp
f0100043:	53                   	push   %ebx                  #4  byte
f0100044:	83 ec 14             	sub    $0x14,%esp            #20 bytes
f0100047:	8b 5d 08             	mov    0x8(%ebp),%ebx
	cprintf("entering test_backtrace %d\n", x);
f010004a:	89 5c 24 04          	mov    %ebx,0x4(%esp)
f010004e:	c7 04 24 60 17 10 f0 	movl   $0xf0101760,(%esp)
f0100055:	e8 74 08 00 00       	call   f01008ce <cprintf>    #4  bytes
	if (x > 0)
f010005a:	85 db                	test   %ebx,%ebx
f010005c:	7e 0d                	jle    f010006b <test_backtrace+0x2b>
		test_backtrace(x-1);
f010005e:	8d 43 ff             	lea    -0x1(%ebx),%eax
f0100061:	89 04 24             	mov    %eax,(%esp)
f0100064:	e8 d7 ff ff ff       	call   f0100040 <test_backtrace>
f0100069:	eb 1c                	jmp    f0100087 <test_backtrace+0x47>
	else
		mon_backtrace(0, 0, 0);
f010006b:	c7 44 24 08 00 00 00 	movl   $0x0,0x8(%esp)
f0100072:	00 
f0100073:	c7 44 24 04 00 00 00 	movl   $0x0,0x4(%esp)
f010007a:	00 
f010007b:	c7 04 24 00 00 00 00 	movl   $0x0,(%esp)
f0100082:	e8 c1 06 00 00       	call   f0100748 <mon_backtrace>
	cprintf("leaving test_backtrace %d\n", x);
f0100087:	89 5c 24 04          	mov    %ebx,0x4(%esp)
f010008b:	c7 04 24 7c 17 10 f0 	movl   $0xf010177c,(%esp)
f0100092:	e8 37 08 00 00       	call   f01008ce <cprintf>
}
```

Each time the function is called `%ebp`, `%ebx`, `x`, `$0xf0101760` and `$eip` is pushed on the stack. The sum is 32 bytes.

> **Exercise 11**

> Implement the backtrace function as specified above. Use the same format as in the example, since otherwise the grading script will be confused. When you think you have it working right, run make grade to see if its output conforms to what our grading script expects, and fix it if it doesn't. *After* you have handed in your Lab 1 code, you are welcome to change the output format of the backtrace function any way you like.

> **Exercise 12**

> Modify your stack backtrace function to display, for each `eip`, the function name, source file name, and line number corresponding to that `eip`.

The first question is quite straight forward. `%ebp` can be read by `read_ebp()` and all other argument and `%eip` can be read from relative position on the stack.

Thes second question involve the implementation of `debuginfo_eip`. This can be easily done by looking at those comments. With the implementation of `debuginfo_eip`, the rest of the question is not hard.

```Diff
diff --git a/kern/kdebug.c b/kern/kdebug.c
index 9547143..e214660 100644
--- a/kern/kdebug.c
+++ b/kern/kdebug.c
@@ -180,6 +180,10 @@ debuginfo_eip(uintptr_t addr, struct Eipdebuginfo *info)
 	//	which one.
 	// Your code here.
 
+	stab_binsearch(stabs, &lline, &rline, N_SLINE, addr);
+	if(lline > rline)
+		return -1;
+	info->eip_line =  stabs[rline].n_desc;
 
 	// Search backwards from the line number for the relevant filename
 	// stab.
diff --git a/kern/monitor.c b/kern/monitor.c
index f8a934a..7bbc4b9 100644
--- a/kern/monitor.c
+++ b/kern/monitor.c
@@ -58,7 +58,32 @@ mon_kerninfo(int argc, char **argv, struct Trapframe *tf)
 int
 mon_backtrace(int argc, char **argv, struct Trapframe *tf)
 {
-	// Your code here.
+    uint32_t *ebp = (uint32_t*)read_ebp();
+    uint32_t eip = ebp[1];
+    struct Eipdebuginfo info;
+
+    cprintf ("Stack backtrace:\n");
+    while (ebp){
+        cprintf ("  ebp %08x  eip %08x  args  ", ebp, eip);
+
+        int i = 2;
+        for (i; i < 7; ++i)
+        {
+			cprintf("%08x ", ebp[i]);
+        }
+        cprintf("\n");
+
+        debuginfo_eip(eip,&info);
+        cprintf ("         %s:%d: %.*s+%d\n",
+                 info.eip_file,
+                 info.eip_line,
+                 info.eip_fn_namelen,
+                 info.eip_fn_name,
+                 ebp[1]-info.eip_fn_addr);
+
+        ebp = (uint32_t*) ebp[0];
+        eip = ebp[1];
+    }
 	return 0;
 }
```