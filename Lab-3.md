### Allocating the Environments Array

> **Exercise 1**

> Modify `mem_init()` in `kern/pmap.c` to allocate and map the `envs`
> array. This array consists of exactly `NENV` instances of the `Env`
> structure allocated much like how you allocated the `pages` array.
> Also like the `pages` array, the memory backing `envs` should also
> be mapped user read-only at `UENVS` (defined in `inc/memlayout.h`)
> so user processes can read from this array.

> You should run your code and make sure `check_kern_pgdir()` succeeds.

This is similar to other changes made to `pgdir`.

```diff
--- a/kern/pmap.c
+++ b/kern/pmap.c
@@ -157,7 +157,8 @@ mem_init(void)

        //////////////////////////////////////////////////////////////////////
        // Make 'envs' point to an array of size 'NENV' of 'struct Env'.
-       // LAB 3: Your code here.
+
+       envs = (struct Env*) boot_alloc(sizeof(struct Env) * NENV);

        //////////////////////////////////////////////////////////////////////
        // Now that we've allocated the initial kernel data structures, we set
@@ -193,7 +194,12 @@ mem_init(void)
        // Permissions:
        //    - the new image at UENVS  -- kernel R, user R
        //    - envs itself -- kernel RW, user NONE
-       // LAB 3: Your code here.
+
+       boot_map_region(kern_pgdir,
+                                       UENVS,
+                                       ROUNDUP((sizeof(struct Env) * NENV), PGSIZE),
+                                       PADDR(envs),
+                                       (PTE_U | PTE_P));

        //////////////////////////////////////////////////////////////////////
        // Use the physical memory that 'bootstack' refers to as the kernel
```

### Creating and Running Environments

> **Exercise 2**

> In the file `env.c`, finish coding the following functions:
>
> - `env_init()`: Initialize all of the `Env` structures in the `envs`
>    array and add them to the `env_free_list`. Also calls
>    `env_init_percpu`, which configures the segmentation hardware with
>    separate segments for privilege level 0 (kernel) and privilege
>    level 3 (user).
>
> - `env_setup_vm()`: Allocate a page directory for a new environment
>    and initialize the kernel portion of the new environment's address
>    space.
>
> - `region_alloc()`: Allocates and maps physical memory for an
>    environment
>
> - `load_icode()`: You will need to parse an ELF binary image, much
>    like the boot loader already does, and load its contents into the
>    user address space of a new environment.
>
> - `env_create()`: Allocate an environment with `env_alloc` and call
>    `load_icode` load an ELF binary into it.
>
> - `env_run()`: Start a given environment running in user mode.
>
> As you write these functions, you might find the new cprintf verb `%e`
> useful -- it prints a description corresponding to an error code. For
> example,
>
> ```lang-c
> r = -E_NO_MEM;
> panic("env_alloc: %e", r);
> ```
>
> will panic with the message `env_alloc: out of memory`.

```diff
diff --git a/kern/env.c b/kern/env.c
index 03f1bb3..41c411a 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -24,7 +24,7 @@ static struct Env *env_free_list; // Free environment list
 // Set up global descriptor table (GDT) with separate segments for
 // kernel mode and user mode.  Segments serve many purposes on the x86.
 // We don't use any of their memory-mapping capabilities, but we need
-// them to switch privilege levels.
+// them to switch privilege levels.
 //
 // The kernel and user segments are identical except for the DPL.
 // To load the SS register, the CPL must equal the DPL.  Thus,
@@ -115,7 +115,19 @@ void
 env_init(void)
 {
  // Set up envs array
- // LAB 3: Your code here.
+
+ memset(envs, 0, sizeof(struct Env) * NENV);
+
+ env_free_list = NULL;
+
+ int i = NENV;
+
+ for (i; i >= 0; i--)
+ {
+   envs[i].env_link = env_free_list;
+   envs[i].env_id = 0;
+   env_free_list = &envs[i];
+ }

  // Per-CPU part of the initialization
  env_init_percpu();
@@ -178,7 +190,9 @@ env_setup_vm(struct Env *e)
  //  pp_ref for env_free to work correctly.
  //    - The functions in kern/pmap.h are handy.

- // LAB 3: Your code here.
+ e->env_pgdir = page2kva(p);
+ memcpy(e->env_pgdir, kern_pgdir, PGSIZE);
+ p->pp_ref++;

  // UVPT maps the env's own page table read-only.
  // Permissions: kernel R, user R
@@ -267,6 +281,15 @@ region_alloc(struct Env *e, void *va, size_t len)
  //   'va' and 'len' values that are not page-aligned.
  //   You should round va down, and round (va + len) up.
  //   (Watch out for corner-cases!)
+ void* lb = (void *)ROUNDDOWN((size_t)va, PGSIZE),
+        * ub = (void *)ROUNDUP((size_t)va+len,PGSIZE);
+    for (lb; lb < ub; lb += PGSIZE)
+    {
+        struct PageInfo * p = page_alloc(0);
+        if (!p)
+            panic("Out of memory");
+        page_insert(e->env_pgdir, p, lb, (PTE_P|PTE_W|PTE_U));
+    }
 }

 //
@@ -322,12 +345,41 @@ load_icode(struct Env *e, uint8_t *binary)
  //  to make sure that the environment starts executing there.
  //  What?  (See env_run() and env_pop_tf() below.)

- // LAB 3: Your code here.
+ struct Elf * elfHeader = (struct Elf *) binary;
+
+ struct Proghdr *ph, *eph;
+
+ // is this a valid ELF?
+ if (elfHeader->e_magic != ELF_MAGIC)
+   panic("Not a valid ELF file!");
+
+ // load each program segment (ignores ph flags)
+ ph = (struct Proghdr *) ((uint8_t *) elfHeader + elfHeader->e_phoff);
+ eph = ph + elfHeader->e_phnum;
+
+ lcr3(PADDR(e->env_pgdir));
+
+ for (; ph < eph; ph++)
+ {
+   // p_pa is the load address of this segment (as well
+   // as the physical address)
+   if (ph->p_type != ELF_PROG_LOAD)
+   {
+     region_alloc(e, (void *)ph->p_va, ph->p_memsz);
+
+     memset((void *)ph->p_va, 0, ph->p_memsz);
+     memcpy((void *)ph->p_va, binary + ph->p_offset, ph->p_filesz);
+   }
+ }
+
+ lcr3(PADDR(kern_pgdir));
+
+ e->env_tf.tf_eip = elfHeader->e_entry;

  // Now map one page for the program's initial stack
  // at virtual address USTACKTOP - PGSIZE.

- // LAB 3: Your code here.
+ region_alloc(e, (void *)USTACKTOP - PGSIZE, PGSIZE);
 }

 //
@@ -340,7 +392,14 @@ load_icode(struct Env *e, uint8_t *binary)
 void
 env_create(uint8_t *binary, enum EnvType type)
 {
- // LAB 3: Your code here.
+ struct Env * e;
+ int i = env_alloc(&e, 0);
+ if (i < 0)
+ {
+   panic("env_create failed: %e", i);
+ }
+ load_icode(e, binary);
+ e->env_type = type;
 }

 //
@@ -455,7 +514,20 @@ env_run(struct Env *e)
  //  and make sure you have set the relevant parts of
  //  e->env_tf to sensible values.

- // LAB 3: Your code here.
+
+ if (curenv != e)
+ {
+   //FIXME: what other states?
+   if (curenv && curenv->env_status == ENV_RUNNING)
+   {
+     curenv->env_status = ENV_RUNNABLE;
+   }
+   curenv = e;
+   curenv->env_status = ENV_RUNNING;
+   curenv->env_runs++;
+   lcr3(PADDR(curenv->env_pgdir));
+ }
+ env_pop_tf(&curenv->env_tf);

  panic("env_run not yet implemented");
 }
```


### Handling Interrupts and Exceptions

> **Exercise 3**

> Read [Chapter 9, Exceptions and
> Interrupts](../../readings/i386/c09.htm) in the [80386 Programmer's
> Manual](../../readings/i386/toc.htm) (or Chapter 5 of the [IA-32
> Developer's Manual](../../readings/ia32/IA32-3A.pdf)), if you
> haven't already.

### Basics of Protected Control Transfer

### Types of Exceptions and Interrupts

### Nested Exceptions and Interrupts

### Setting Up the IDT

> **Exercise 4**

> Edit `trapentry.S` and `trap.c` and implement the features
> described above. The macros `TRAPHANDLER` and `TRAPHANDLER_NOEC` in
> `trapentry.S` should help you, as well as the T\_\* defines in
> `inc/trap.h`. You will need to add an entry point in `trapentry.S`
> (using those macros) for each trap defined in `inc/trap.h`, and you'll
> have to provide `_alltraps` which the `TRAPHANDLER` macros refer to. You
> will also need to modify `trap_init()` to initialize the `idt` to point
> to each of these entry points defined in `trapentry.S`; the `SETGATE`
> macro will be helpful here.
>
> Your `_alltraps` should:
>
> 1.  push values to make the stack look like a struct Trapframe
> 2.  load `GD_KD` into `%ds` and `%es`
> 3.  `pushl %esp` to pass a pointer to the Trapframe as an argument to
>     trap()
> 4.  `call trap` (can `trap` ever return?)
>
> Consider using the `pushal` instruction; it fits nicely with the layout
> of the `struct Trapframe`.
>
> Test your trap handling code using some of the test programs in the
> `user` directory that cause exceptions before making any system calls,
> such as `user/divzero`. You should be able to get make grade to succeed
> on the `divzero`, `softint`, and `badsegment` tests at this point.

```diff
diff --git a/kern/env.c b/kern/env.c
index 41c411a..8436f55 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -282,14 +282,14 @@ region_alloc(struct Env *e, void *va, size_t len)
  //   You should round va down, and round (va + len) up.
  //   (Watch out for corner-cases!)
  void* lb = (void *)ROUNDDOWN((size_t)va, PGSIZE),
-        * ub = (void *)ROUNDUP((size_t)va+len,PGSIZE);
-    for (lb; lb < ub; lb += PGSIZE)
-    {
-        struct PageInfo * p = page_alloc(0);
-        if (!p)
-            panic("Out of memory");
-        page_insert(e->env_pgdir, p, lb, (PTE_P|PTE_W|PTE_U));
-    }
+   * ub = (void *)ROUNDUP((size_t)va+len+0,PGSIZE);
+ for (lb; lb < ub; lb += PGSIZE)
+ {
+   struct PageInfo * p = page_alloc(0);
+   if (!p)
+     panic("Out of memory");
+   page_insert(e->env_pgdir, p, lb, (PTE_P|PTE_W|PTE_U));
+ }
 }

 //
@@ -363,7 +363,7 @@ load_icode(struct Env *e, uint8_t *binary)
  {
    // p_pa is the load address of this segment (as well
    // as the physical address)
-   if (ph->p_type != ELF_PROG_LOAD)
+   if (ph->p_type == ELF_PROG_LOAD)
    {
      region_alloc(e, (void *)ph->p_va, ph->p_memsz);

@@ -372,14 +372,14 @@ load_icode(struct Env *e, uint8_t *binary)
    }
  }

- lcr3(PADDR(kern_pgdir));
-
  e->env_tf.tf_eip = elfHeader->e_entry;

  // Now map one page for the program's initial stack
  // at virtual address USTACKTOP - PGSIZE.

  region_alloc(e, (void *)USTACKTOP - PGSIZE, PGSIZE);
+
+ lcr3(PADDR(kern_pgdir));
 }

 //
diff --git a/kern/trap.c b/kern/trap.c
index 82c517d..becc94e 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -58,6 +58,9 @@ static const char *trapname(int trapno)
  return "(unknown trap)";
 }

+#define MAX_IDT_NUM 256
+#define GATE_DPL 3
+extern uint32_t trap_handlers[];

 void
 trap_init(void)
@@ -66,7 +69,29 @@ trap_init(void)

  // LAB 3: Your code here.

- // Per-CPU setup
+ // int i = 0;
+ // for ( ; i < 16 ; i++) {
+ //  SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
+ // }
+
+ // SETGATE(idt[T_BRKPT], 0, GD_KT, trap_handlers[T_BRKPT], 3);
+
+ // SETGATE(idt[T_SYSCALL], 0, GD_KT, trap_handlers[T_SYSCALL], 3);
+
+   int i = 0;
+  for (; i < 32; ++i) {
+ SETGATE(idt[i], 1, GD_KT, trap_handlers[i], 0);
+  }
+  SETGATE(idt[T_NMI], 0, GD_KT, trap_handlers[T_NMI], 0);
+
+  for (; i < 48 ; ++i) {
+ SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
+  }
+  SETGATE(idt[T_BRKPT], 0, GD_KT, trap_handlers[T_BRKPT], GATE_DPL);
+
+  SETGATE(idt[T_SYSCALL], 0, GD_KT, trap_handlers[T_SYSCALL], GATE_DPL);
+
+ // Per-CPU setup
  trap_init_percpu();
 }

@@ -205,6 +230,11 @@ page_fault_handler(struct Trapframe *tf)

  // LAB 3: Your code here.

+ if (tf->tf_cs == GD_KT) {
+   print_trapframe(tf);
+   panic("kernel page fault va %08x\n", fault_va);
+ }
+
  // We've already handled kernel-mode exceptions, so if we get here,
  // the page fault happened in user mode.

diff --git a/kern/trapentry.S b/kern/trapentry.S
index 22fc640..7476a2a 100644
--- a/kern/trapentry.S
+++ b/kern/trapentry.S
@@ -20,26 +20,26 @@
  *   void NAME();
  * where NAME is the argument passed to TRAPHANDLER.
  */
-#define TRAPHANDLER(name, num)           \
- .globl name;    /* define global symbol for 'name' */ \
- .type name, @function;  /* symbol type is function */   \
- .align 2;   /* align function definition */   \
- name:     /* function starts here */    \
- pushl $(num);             \
- jmp _alltraps
+#define TRAPHANDLER(name, num)                      \
+    .globl name;        /* define global symbol for 'name' */   \
+    .type name, @function;  /* symbol type is function */       \
+    .align 2;       /* align function definition */     \
+    name:           /* function starts here */      \
+    pushl $(num);                           \
+    jmp _alltraps

 /* Use TRAPHANDLER_NOEC for traps where the CPU doesn't push an error code.
  * It pushes a 0 in place of the error code, so the trap frame has the same
  * format in either case.
  */
-#define TRAPHANDLER_NOEC(name, num)          \
- .globl name;              \
- .type name, @function;            \
- .align 2;             \
- name:               \
- pushl $0;             \
- pushl $(num);             \
- jmp _alltraps
+#define TRAPHANDLER_NOEC(name, num)                 \
+    .globl name;                            \
+    .type name, @function;                      \
+    .align 2;                           \
+    name:                               \
+    pushl $0;                           \
+    pushl $(num);                           \
+    jmp _alltraps

 .text

@@ -47,9 +47,52 @@
  * Lab 3: Your code here for generating entry points for the different traps.
  */

-
-
+    TRAPHANDLER_NOEC(thdlr0, 0)
+    TRAPHANDLER_NOEC(thdlr1, 1)
+    TRAPHANDLER_NOEC(thdlr2, 2)
+    TRAPHANDLER_NOEC(thdlr3, 3)
+    TRAPHANDLER_NOEC(thdlr4, 4)
+    TRAPHANDLER_NOEC(thdlr5, 5)
+    TRAPHANDLER_NOEC(thdlr6, 6)
+    TRAPHANDLER_NOEC(thdlr7, 7)
+    TRAPHANDLER(thdlr8, 8)
+    TRAPHANDLER_NOEC(thdlr9, 9)
+    TRAPHANDLER(thdlr10, 10)
+    TRAPHANDLER(thdlr11, 11)
+    TRAPHANDLER(thdlr12, 12)
+    TRAPHANDLER(thdlr13, 13)
+    TRAPHANDLER(thdlr14, 14)
+    TRAPHANDLER_NOEC(thdlr15, 15)
 /*
  * Lab 3: Your code here for _alltraps
  */

+_alltraps:
+    pushl %ds
+    pushl %es
+    pushal
+    movw $GD_KD, %ax
+    movw %ax, %ds
+    movw %ax, %es
+    pushl %esp
+    call trap
+
+.data
+.globl trap_handlers
+trap_handlers:
+    .long thdlr0
+    .long thdlr1
+    .long thdlr2
+    .long thdlr3
+    .long thdlr4
+    .long thdlr5
+    .long thdlr6
+    .long thdlr7
+    .long thdlr8
+    .long thdlr9
+    .long thdlr10
+    .long thdlr11
+    .long thdlr12
+    .long thdlr13
+    .long thdlr14
+    .long thdlr15
```

> **Questions**

> Answer the following questions in your `answers-lab3.txt`:
>
> 1.  What is the purpose of having an individual handler function for
>     each exception/interrupt? (i.e., if all exceptions/interrupts were
>     delivered to the same handler, what feature that exists in the
>     current implementation could not be provided?)

Individual handler functions enable JOS to push their interrupt code on the stack to treat them differently. If they are delivered to the same function, there is not a easy way to differentiate each interrupt inside the handler function.

> 2.  Did you have to do anything to make the `user/softint` program
>     behave correctly? The grade script expects it to produce a general
>     protection fault (trap 13), but `softint`'s code says `int $14`.
>     *Why* should this produce interrupt vector 13? What happens if the
>     kernel actually allows `softint`'s `int $14` instruction to invoke
>     the kernel's page fault handler (which is interrupt vector 14)?

The exception 14 is page fault whose protection bit is set 0. When user trigger exception 14, the system found that user program does no have the corresponding privilege and therefore trigger the general protection fault with exception number 13.

Part B: Page Faults, Breakpoints Exceptions, and System Calls
-------------------------------------------------------------

Now that your kernel has basic exception handling capabilities, you will
refine it to provide important operating system primitives that depend
on exception handling.

### Handling Page Faults

> **Exercise 5**

> Modify `trap_dispatch()` to dispatch page fault exceptions
> to `page_fault_handler()`. You should now be able to get make grade to
> succeed on the `faultread`, `faultreadkernel`, `faultwrite`, and
> `faultwritekernel` tests. If any of them don't work, figure out why and
> fix them. Remember that you can boot JOS into a particular user program
> using make run-*x* or make run-*x*-nox.

```diff
diff --git a/kern/trap.c b/kern/trap.c
index becc94e..326830c 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -169,6 +169,9 @@ trap_dispatch(struct Trapframe *tf)
        // Handle processor exceptions.
        // LAB 3: Your code here.

+       if(tf->tf_trapno == T_PGFLT)
+               page_fault_handler(tf);
+
        // Unexpected trap: The user process or the kernel has a bug.
        print_trapframe(tf);
        if (tf->tf_cs == GD_KT)
```

### The Breakpoint Exception

The breakpoint exception, interrupt vector 3 (`T_BRKPT`), is normally
used to allow debuggers to insert breakpoints in a program's code by
temporarily replacing the relevant program instruction with the special
1-byte `int3` software interrupt instruction. In JOS we will abuse this
exception slightly by turning it into a primitive pseudo-system call
that any user environment can use to invoke the JOS kernel monitor. This
usage is actually somewhat appropriate if we think of the JOS kernel
monitor as a primitive debugger. The user-mode implementation of
`panic()` in `lib/panic.c`, for example, performs an `int3` after
displaying its panic message.

> **Exercise 6**

> Modify `trap_dispatch()` to make breakpoint exceptions
> invoke the kernel monitor. You should now be able to get make grade to
> succeed on the `breakpoint` test.

``` diff
diff --git a/kern/trap.c b/kern/trap.c
index 326830c..65aa21c 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -172,6 +172,9 @@ trap_dispatch(struct Trapframe *tf)
  if(tf->tf_trapno == T_PGFLT)
    page_fault_handler(tf);

+ if(tf->tf_trapno == T_BRKPT)
+   monitor(tf);
+
  // Unexpected trap: The user process or the kernel has a bug.
  print_trapframe(tf);
  if (tf->tf_cs == GD_KT)
```

> **Questions**

> 3.  The break point test case will either generate a break point
>     exception or a general protection fault depending on how you
>     initialized the break point entry in the IDT (i.e., your call to
>     `SETGATE` from `trap_init`). Why? How do you need to set it up in
>     order to get the breakpoint exception to work as specified above and
>     what incorrect setup would cause it to trigger a general protection
>     fault?

I need to set the DPL of `T_BRKPT` as `3` in order to let user generate a breakpoint exception without trigger general protection fault. Incorrectly setting up DPL of other privilege will cause general protection fault.

> 4.  What do you think is the point of these mechanisms, particularly in
>     light of what the `user/softint` test program does?

These mechanism is intended to protect the system from malicious user land application, as unintended trigger of interrupt might cause problem for the kernel.

### System calls

> **Exercise 7**

> Add a handler in the kernel for interrupt vector `T_SYSCALL`. You
> will have to edit `kern/trapentry.S` and `kern/trap.c`'s
> `trap_init()`. You also need to change `trap_dispatch()` to handle
> the system call interrupt by calling `syscall()` (defined in
> `kern/syscall.c`) with the appropriate arguments, and then arranging
> for the return value to be passed back to the user process in
> `%eax`.  Finally, you need to implement `syscall()` in
> `kern/syscall.c`. Make sure `syscall()` returns `-E_NO_SYS` if the
> system call number is invalid. You should read and understand
> `lib/syscall.c` (especially the inline assembly routine) in order to
> confirm your understanding of the system call interface. You may
> also find it helpful to read `inc/syscall.h`.

> Run the `user/hello` program under your kernel (make run-hello). It
> should print "`hello, world`" on the console and then cause a page fault
> in user mode. If this does not happen, it probably means your system
> call handler isn't quite right. You should also now be able to get make
> grade to succeed on the `testbss` test.

``` diff
diff --git a/kern/syscall.c b/kern/syscall.c
index 3e11eee..766a902 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -21,6 +21,7 @@ sys_cputs(const char *s, size_t len)
  // Destroy the environment if not.

  // LAB 3: Your code here.
+ user_mem_assert(curenv, s, len, PTE_U);

  // Print the string supplied by the user.
  cprintf("%.*s", len, s);
@@ -69,10 +70,16 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
  // Call the function corresponding to the 'syscallno' parameter.
  // Return any appropriate return value.
  // LAB 3: Your code here.
-
- panic("syscall not implemented");
-
  switch (syscallno) {
+ case SYS_cputs:
+   sys_cputs((char *)a1,(size_t) a2);
+   return 0;
+ case SYS_cgetc:
+   return sys_cgetc();
+ case SYS_getenvid:
+   return sys_getenvid();
+ case SYS_env_destroy:
+   return sys_env_destroy((envid_t)a1);
  default:
    return -E_NO_SYS;
  }
diff --git a/kern/trap.c b/kern/trap.c
index 65aa21c..d843104 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -169,11 +169,26 @@ trap_dispatch(struct Trapframe *tf)
  // Handle processor exceptions.
  // LAB 3: Your code here.

- if(tf->tf_trapno == T_PGFLT)
+ if(tf->tf_trapno == T_PGFLT){
    page_fault_handler(tf);
+   return;
+ }

- if(tf->tf_trapno == T_BRKPT)
+ if(tf->tf_trapno == T_BRKPT){
    monitor(tf);
+   return;
+ }
+
+ if(tf->tf_trapno == T_SYSCALL) {
+   if ((tf->tf_regs.reg_eax = syscall(tf->tf_regs.reg_eax,
+                      tf->tf_regs.reg_edx,
+                      tf->tf_regs.reg_ecx,
+                      tf->tf_regs.reg_ebx,
+                      tf->tf_regs.reg_edi,
+                      tf->tf_regs.reg_esi))<0)
+     panic("Invalid syscall");
+   return ;
+ }

  // Unexpected trap: The user process or the kernel has a bug.
  print_trapframe(tf);
```

### User-mode startup

> **Exercise 8**

> Add the required code to the user library, then boot your
> kernel. You should see `user/hello` print `hello, world` and then
> print `i am environment 00001000`. `user/hello` then attempts to
> "exit" by calling `sys_env_destroy()` (see `lib/libmain.c` and
> `lib/exit.c`). Since the kernel currently only supports one user
> environment, it should report that it has destroyed the only
> environment and then drop into the kernel monitor. You should be
> able to get make grade to succeed on the `hello` test.

```
diff --git a/lib/libmain.c b/lib/libmain.c
index 8a14b29..17ec5eb 100644
--- a/lib/libmain.c
+++ b/lib/libmain.c
@@ -13,7 +13,7 @@ libmain(int argc, char **argv)
 {
  // set thisenv to point at our Env structure in envs[].
  // LAB 3: Your code here.
- thisenv = 0;
+ thisenv = (struct Env *) envs + ENVX(sys_getenvid());

  // save the name of the program so that panic() can use it
  if (argc > 0)
```

### Page faults and memory protection

> **Exercise 9**

> Change `kern/trap.c` to panic if a page fault happens in kernel
> mode.

> Hint: to determine whether a fault happened in user mode or in
> kernel mode, check the low bits of the `tf_cs`.

> Read `user_mem_assert` in `kern/pmap.c` and implement
> `user_mem_check` in that same file.  Change `kern/syscall.c` to
> sanity check arguments to system calls.  Boot your kernel, running
> `user/buggyhello`. The environment should be destroyed, and the
> kernel should *not* panic. You should see:

> ```lang-html
> [00001000] user_mem_check assertion failure for va 00000001
> [00001000] free env 00001000
> Destroyed the only environment - nothing more to do!
> ```

> Finally, change `debuginfo_eip` in `kern/kdebug.c` to call
> `user_mem_check` on `usd`, `stabs`, and `stabstr`. If you now run
> `user/breakpoint`, you should be able to run backtrace from the
> kernel monitor and see the backtrace traverse into `lib/libmain.c`
> before the kernel panics with a page fault. What causes this page
> fault? You don't need to fix it, but you should understand why it
> happens.

Note that the same mechanism you just implemented also works for
malicious user applications (such as `user/evilhello`).

> **Exercise 10**

> Boot your kernel, running `user/evilhello`. The environment
> should be destroyed, and the kernel should not panic. You should see:
>
> ```lang-html
> [00000000] new env 00001000
> [00001000] user_mem_check assertion failure for va f0100020
> [00001000] free env 00001000
> ```

```diff
diff --git a/kern/pmap.c b/kern/pmap.c
index f4f0f6e..77c8af6 100644
--- a/kern/pmap.c
+++ b/kern/pmap.c
@@ -569,7 +569,15 @@ int
 user_mem_check(struct Env *env, const void *va, size_t len, int perm)
 {
  // LAB 3: Your code here.
-
+ uintptr_t i = (uintptr_t) ROUNDDOWN(va, PGSIZE);
+ for (i; i < (uintptr_t) ROUNDUP(va + len + 1, PGSIZE); i += PGSIZE)
+ {
+   pte_t* pte = pgdir_walk(env->env_pgdir, (void*)i, 0);
+   if(!pte || i >= ULIM || ((*pte) & perm) != perm){
+     user_mem_check_addr = i > (uintptr_t) va ? i : (uintptr_t) va;
+     return -E_FAULT;
+   }
+ }
  return 0;
 }
```
