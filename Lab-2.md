Part 1: Physical Page Management
--------------------------------
> **Exercise 1**

> In the file `kern/pmap.c`, you must implement code for the following functions (probably in the order given).
> - `boot_alloc()`
> - `mem_init()` (only up to the call to `check_page_free_list()`)
> - `page_init()`
> - `page_alloc()`
> - `page_free()`
> `check_page_free_list()` and `check_page_alloc()` test your physical page allocator. You should boot JOS and see whether `check_page_alloc()` reports success. Fix your code so that it passes. You may find it helpful to add your own `assert()`s to verify that your assumptions are correct.

Part 2: Virtual Memory
----------------------

> **Exercise 2**

> Look at chapters 5 and 6 of the [Intel 80386 Reference Manual](../../readings/i386/toc.htm), if you haven't done so already.  Read the sections about page translation and page-based protection closely (5.2 and 6.4). We recommend that you also skim the sections about segmentation; while JOS uses paging for virtual memory and protection, segment translation and segment-based protection cannot be disabled on the x86, so you will need a basic understanding of it.

### Virtual, Linear, and Physical Addresses

> **Exercise 3**

> While GDB can only access QEMU's memory by virtual address, it's often useful to be able to inspect physical memory while setting up virtual memory. Review the QEMU [monitor commands](../../labguide/#qemu) from the lab tools guide, especially the `xp` command, which lets you inspect physical memory. To access the QEMU monitor, press Ctrl-a c in the terminal (the same binding returns to the serial console). Use the xp command in the QEMU monitor and the x command in GDB to inspect memory at corresponding physical and virtual addresses and make sure you see the same data.
> Our patched version of QEMU provides an `info pg` command that may also prove useful: it shows a compact but detailed representation of the current page tables, including all mapped memory ranges, permissions, and flags. Stock QEMU also provides an info mem command that shows an overview of which ranges of virtual memory are mapped and with what permissions.

> **Question**

> 1.  Assuming that the following JOS kernel code is correct, what type should variable `x` have, `uintptr_t` or `physaddr_t`?
>
>    ```lang-c
>    mystery_t x;
>    char* value = return_a_pointer();
>    *value = 10;
>    x = (mystery_t) value;
>    ```

### Reference counting

### Page Table Management

> **Exercise 4**

> In the file `kern/pmap.c`, you must implement code for the following
> functions.

> 1. `pgdir_walk()`
> 2. `boot_map_region()`
> 3. `page_lookup()`
> 4. `page_remove()`
> 5. `page_insert()`

> `check_page()`, called from `mem_init()`, tests your page table
> management routines. You should make sure it reports success before
> proceeding.

Part 3: Kernel Address Space
----------------------------

### Permissions and Fault Isolation

### Initializing the Kernel Address Space

Now you'll set up the address space above `UTOP`: the kernel part of the
address space. `inc/memlayout.h` shows the layout you should use. You'll
use the functions you just wrote to set up the appropriate linear to
physical mappings.

> **Exercise 5**

> Fill in the missing code in `mem_init()` after the call to
> `check_page()`.

Your code should now pass the `check_kern_pgdir()` and
`check_page_installed_pgdir()` checks.

> Question
> 
> 2.  What entries (rows) in the page directory have been filled in at
>     this point? What addresses do they map and where do they point? In
>     other words, fill out this table as much as possible:
> 
>     | Entry   | Base Virtual Address   | Points to (logically):                  |
>     | ------- | ---------------------- | --------------------------------------- |
>     | 1023    | ?                      | Page table for top 4MB of phys memory   |
>     | 1022    | ?                      | ?                                       |
>     | .       | ?                      | ?                                       |
>     | .       | ?                      | ?                                       |
>     | .       | ?                      | ?                                       |
>     | 2       | 0x00800000             | ?                                       |
>     | 1       | 0x00400000             | ?                                       |
>     | 0       | 0x00000000             | [see next question]                     |
> 
> 3.  (From Lecture 3) We have placed the kernel and user environment in
>     the same address space. Why will user programs not be able to read
>     or write the kernel's memory? What specific mechanisms protect the
>     kernel memory?
> 4.  What is the maximum amount of physical memory that this operating
>     system can support? Why?
> 5.  How much space overhead is there for managing memory, if we actually
>     had the maximum amount of physical memory? How is this overhead
>     broken down?
> 6.  Revisit the page table setup in `kern/entry.S` and
>     `kern/entrypgdir.c`. Immediately after we turn on paging, EIP is
>     still a low number (a little over 1MB). At what point do we
>     transition to running at an EIP above KERNBASE? What makes it
>     possible for us to continue executing at a low EIP between when we
>     enable paging and when we begin running at an EIP above KERNBASE?
>     Why is this transition necessary?

### Address Space Layout Alternatives

The address space layout we use in JOS is not the only one possible. An
operating system might map the kernel at low linear addresses while
leaving the *upper* part of the linear address space for user processes.
x86 kernels generally do not take this approach, however, because one of
the x86's backward-compatibility modes, known as *virtual 8086 mode*, is
"hard-wired" in the processor to use the bottom part of the linear
address space, and thus cannot be used at all if the kernel is mapped
there.

It is even possible, though much more difficult, to design the kernel so
as not to have to reserve *any* fixed portion of the processor's linear
or virtual address space for itself, but instead effectively to allow
allow user-level processes unrestricted use of the *entire* 4GB of
virtual address space - while still fully protecting the kernel from
these processes and protecting different processes from each other!

Generalize the kernel's memory allocation system to support pages of a
variety of power-of-two allocation unit sizes from 4KB up to some
reasonable maximum of your choice. Be sure you have some way to divide
larger allocation units into smaller ones on demand, and to coalesce
multiple small allocation units back into larger units when possible.
Think about the issues that might arise in such a system.

**This completes the lab.** Make sure you pass all of the make grade
tests and don't forget to write up your answers to the questions in
`answers-lab2.txt`.  Commit your changes (including adding
`answers-lab2.txt`) and type `make handin` in the `lab` directory to
hand in your lab.
