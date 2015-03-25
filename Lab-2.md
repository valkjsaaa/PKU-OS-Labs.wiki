Self Assessment
---------------

I have finished all the exercise and question. In addition, I have finshied 2 more challenges.

Question Detail
---------------

Part 1: Physical Page Management
================================
> **Exercise 1**

> In the file `kern/pmap.c`, you must implement code for the following functions (probably in the order given).
> - `boot_alloc()`
> - `mem_init()` (only up to the call to `check_page_free_list()`)
> - `page_init()`
> - `page_alloc()`
> - `page_free()`
> `check_page_free_list()` and `check_page_alloc()` test your physical page allocator. You should boot JOS and see whether `check_page_alloc()` reports success. Fix your code so that it passes. You may find it helpful to add your own `assert()`s to verify that your assumptions are correct.

* `boot_alloc()`

This question is quite straight forward. I move the `nextfree` pointer forward n byte and round up to `PGSIZE`.

* `mem_init()`

This function inset the page directory itself as a page table inside its self. The page directory is inserted as a read only page for user, which prevent malicious modification from user space. Then this function alloc a total number of npages of `PageInfo` sturcture and set all the bits to zero.

* `page_init()`

The `page_init()` function set up the `page_free_list`. Each `PageInfo` is conpiosed of two components `pp_ref` and `pp_link`, which is responsible for holding the reference count and the address of next PageInfo structure.

The memory is seprated into serveral parts: BIOS Structure, Base Memory, IO Hole, Kernel Memory and Free Extended Memory.

    * BIOS Structure is located at the first (0) page of the memory and should be marked as used.
    * Base Memory is located from the second (1) page to the `npages_basenum` page and should be marked as free.
    * IO Hole is located from the `npages_basenum + 1` page to the start of extended memory.

    Then it comes the tricky part:
    * The top of the kernel memory is hard to calculate. Instead, I use a more easy way to get the top of the Kernel address space. As the `boot_alloc` function will return the current top of the pointer when called with `NULL`. I use this finction to get current kerenl size by substract the return value with `KERNBASE`.
    * Everything else is free extended memory.

* `page_alloc()`

The `page_alloc` function is trival. It only needs to make sure that page_free_list is updated correctly.

* `page_free()`

The `page_free` function is as trival as the `page_alloc` function...

Part 2: Virtual Memory
======================

> **Exercise 2**

> Look at chapters 5 and 6 of the [Intel 80386 Reference Manual](../../readings/i386/toc.htm), if you haven't done so already.  Read the sections about page translation and page-based protection closely (5.2 and 6.4). We recommend that you also skim the sections about segmentation; while JOS uses paging for virtual memory and protection, segment translation and segment-based protection cannot be disabled on the x86, so you will need a basic understanding of it.

Done.

### Virtual, Linear, and Physical Addresses

> **Exercise 3**

> While GDB can only access QEMU's memory by virtual address, it's often useful to be able to inspect physical memory while setting up virtual memory. Review the QEMU [monitor commands](../../labguide/#qemu) from the lab tools guide, especially the `xp` command, which lets you inspect physical memory. To access the QEMU monitor, press Ctrl-a c in the terminal (the same binding returns to the serial console). Use the xp command in the QEMU monitor and the x command in GDB to inspect memory at corresponding physical and virtual addresses and make sure you see the same data.
> Our patched version of QEMU provides an `info pg` command that may also prove useful: it shows a compact but detailed representation of the current page tables, including all mapped memory ranges, permissions, and flags. Stock QEMU also provides an info mem command that shows an overview of which ranges of virtual memory are mapped and with what permissions.

Neat! I can finally quit qemu with out `kill` or `killall`.

> **Question**

> 1.  Assuming that the following JOS kernel code is correct, what type should variable `x` have, `uintptr_t` or `physaddr_t`?
>
>    ```lang-c
>    mystery_t x;
>    char* value = return_a_pointer();
>    *value = 10;
>    x = (mystery_t) value;
>    ```

Because `x` was derefenced in the code. It should not be `physaddr_t` as every memory access now is handled by MMU and MMU will automatically treat every address as virtual address and preform translation. A physical address therefore will yield a wrong result.

### Reference counting

### Page Table Management

> **Exercise 4**

> In the file `kern/pmap.c`, you must implement code for the following functions.
> 1. `pgdir_walk()`
> 2. `boot_map_region()`
> 3. `page_lookup()`
> 4. `page_remove()`
> 5. `page_insert()`
> `check_page()`, called from `mem_init()`, tests your page table management routines. You should make sure it reports success before proceeding.

* `pgdir_walk()`

This function is really handy in later code. It can find (or even create) the page table entry for any given virtual address. The implementation, in contrast, is quite straight forward.

Notably, my first implementation for this function does not pass the test as I take advantage of the self mapping characterics of the page directory, which has not been set up during the kernel set up the memory mapping.

* `boot_map_region()`

This fucntion is for kernel to map a certain area of physical memory to virtual address. The function basically loop through each physical page in the area and map them to the correct location of virtual memory using `pgdir_walk`.

* `page_lookup()`

This function takes a virtual address and locate the `PageInfo` structure responsible for its memory management. The side effect of this function is that is change the pointer that the pointer `pte_store` points to the page table entry of virtual address `va`. I use `pgdir_walk` to locate the page table entry, and use the physical address to locate the target `PageInfo`.

* `page_remove()`

This function is invoked to remove a page from page table. The page table entry is cleared and the physical page is derefenced.

* `page_insert()`

This function insert a physical page at a specific virtual address. The comment section asked me not to distinguish the special case mentioned, which is excatly how I finished this function in the beginning.

A better solution is done by checking whether the page is already mapped at the same virtual address. If not the previous page is removed and the reference count of the current page is incremented. Then no matter what physical page is mapped to this virtual address. The page table entry is set to current page.

Part 3: Kernel Address Space
============================

### Permissions and Fault Isolation

### Initializing the Kernel Address Space

> **Exercise 5**

> Fill in the missing code in `mem_init()` after the call to `check_page()`.

The rest of `mem_init()` maps currently known physical address to virtual space. I mapped kernel stack, page directory itself, `PageInfo` array into page directory.

> Question
>
> 2.  What entries (rows) in the page directory have been filled in at this point? What addresses do they map and where do they point? In other words, fill out this table as much as possible:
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

| Entry   | Base Virtual Address   | Points to (logically):                  |
| ------- | ---------------------- | --------------------------------------- |
| 1023    | 0xFFC00000             | Kernel space                            |
| ...     | ...                    | ...                                     |
| 960     | 0xF0000000             | End of kernel space, PageInfo array     |
| 959     | 0xEFC00000             | Kernel stack                            |
| 958     | 0xEF800000             | Kernel stack                            |
| 957     | 0xEF400000             | Kernel page directory                   |
| 956     | 0xEF000000             | PageInfo Array                          |
| 955     | 0xEEC00000             | Empty                                   |
| ...     | ...                    | ...                                     |
| 1       | 0x00400000             | Empty                                   |
| 0       | 0x00000000             | [see next question]                     |

> 3.  (From Lecture 3) We have placed the kernel and user environment in the same address space. Why will user programs not be able to read or write the kernel's memory? What specific mechanisms protect the kernel memory?

As user mode program run under ring 3. They are not able to access (read or write) those pages whose page table entry have the `PTE_U` bit unset.

> 4.  What is the maximum amount of physical memory that this operating system can support? Why?

The kernel map 1 page for `PageInfo` struct. As each `PageInfo` is composed of a 32-bit pointer and a 16-bit reference count. With default alignment, it will cost 8 bytes to store. Therefore, a total amount of 512 PageInfo can be stored in this page. As a result, The total amount of physical memory it can support is 2GiB.

> 5.  How much space overhead is there for managing memory, if we actually had the maximum amount of physical memory? How is this overhead broken down?

Currently, as the operating system can only support 2GiB of RAM, a total amount of 2^19 page can be mapped. Therefore, a total number of 2^22 bytes of memory is consumed to index those memory. The overhead is 4MiB.

> 6.  Revisit the page table setup in `kern/entry.S` and `kern/entrypgdir.c`. Immediately after we turn on paging, EIP is still a low number (a little over 1MB). At what point do we transition to running at an EIP above KERNBASE? What makes it possible for us to continue executing at a low EIP between when we enable paging and when we begin running at an EIP above KERNBASE? Why is this transition necessary?

The `ljmp` instruction jumps form lower `%eip` to a higher `%eip`. Because BIOS is programmed to have only access to lower address while later kernel jobs require it to access to more space, this transition is necessary.

> Challenge! We consumed many physical pages to hold the page tables for the KERNBASE mapping. Do a more space-efficient job using the `PTE_PS` ("Page Size") bit in the page directory entries. This bit was not supported in the original 80386, but is supported on more recent x86 processors. You will therefore have to refer to Volume 3 of the current Intel manuals. Make sure you design the kernel to use this optimization only on processors that support it!

I implemented a `boot_map_large_region` function to use super page to map a large amount of memory. This function first call `CPUID` instruction with `%eax` set to 1 for functionality detection. The 3rd bit of the returned `%edx` value is examined to determine for page size support. If set, the virtual and physial's lower bit is asserted to make sure they share the same lower 22 bits. If yes, I insert page directory entry with `PTE_PS`. If unset, original `boot_map_region` function is called to ensure backward compatibility.

> Challenge! Extend the JOS kernel monitor with commands to:

> - Display in a useful and easy-to-read format all of the physical page mappings (or lack thereof) that apply to a particular range of virtual/linear addresses in the currently active address space. For example, you might enter 'showmappings 0x3000 0x5000' to display the physical page mappings and corresponding permission bits that apply to the pages at virtual addresses 0x3000, 0x4000, and 0x5000.

I implemented a `mon_showmappings` function. This function parse the address passed as string using `strtol` function in `string.h` and send it to another function I implemented called `internal_showmappings`. The `internal_showmappings` function loop through each page mapped and print out their virtual address and physical address.

> - Explicitly set, clear, or change the permissions of any mapping in the current address space.

I implemented a `mon_setperm` function. This function parser the address using similar method and find out the corresponding page table entry using the handy `pgdir_walk` function. Then I set the permission bits and printout the final mapping using `internal_showmappings` function.

> - Dump the contents of a range of memory given either a virtual or physical address range. Be sure the dump code behaves correctly when the range extends across page boundaries!

Dumping a virtual address is easy. The function just iterate through each element inside that range and print it in hexadecimal format. In contrast, there is neither a easy or complete solution to this problem. I have heard serveral solution, and all of them have some defects. One possible solution is use `pgdir_walk` to iterate through all the virtual address to find out the actrual virtual address for content access. But as `pgdir_walk` is designed to work when `entry_pgdir` is set as page directory, I believe this is not a correct solution when `kern_pgdir` is loaded. In my implementation, I simply use `KADDR` to convert physical address to virtual address. This cost less time and also works when `entry_pgdir` is used a page directory.

> - Do anything else that you think might be useful later for debugging the kernel. (There's a good chance it will be!)

A `gdb` is alread enough, there is nothing else I would like to implement...
