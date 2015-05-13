## Summary

I have finished all the exercises/questions. In addition, I have achieved 1 challenges.

<!-- TODO: More Challengs? -->

Part A: Multiprocessor Support and Cooperative Multitasking
-----------------------------------------------------------

### Multiprocessor Support

> **Exercise 1**

> Implement `mmio_map_region` in `kern/pmap.c`. To see how this is
> used, look at the beginning of `lapic_init` in `kern/lapic.c`.
> You'll have to do the next exercise, too, before the tests for
> `mmio_map_region` will run.

At each function call. This function maps a region in each function call from `MMIOBASE`. Each processor call this function once upon their initialization.

```diff
diff --git a/kern/pmap.c b/kern/pmap.c
index 1ff4acf..3e4d96e 100644
--- a/kern/pmap.c
+++ b/kern/pmap.c
@@ -285,7 +285,6 @@ mem_init_mp(void)
    //     Permissions: kernel RW, user NONE
    //
    // LAB 4: Your code here:
-
 }

 // --------------------------------------------------------------
@@ -328,7 +327,7 @@ page_init(void)
    page_free_list = NULL;
    size_t i;
    for (i = 0; i < npages; i++) {
-       if (i == 0){
+       if (i == 0 || i == PGNUM(MPENTRY_PADDR)) {
            pages[i].pp_ref = 0;
            pages[i].pp_link = NULL;
        }else if (i < npages_basemem){
@@ -611,7 +610,18 @@ mmio_map_region(physaddr_t pa, size_t size)
    // Hint: The staff solution uses boot_map_region.
    //
    // Your code here:
-   panic("mmio_map_region not implemented");
+
+   uintptr_t current_base = base;
+   base += ROUNDUP(size, PGSIZE);
+   if (base > MMIOLIM)
+       panic("MMIO overflow");
+   boot_map_region(kern_pgdir,
+                   current_base,
+                   ROUNDUP(size, PGSIZE),
+                   pa,
+                   PTE_W | PTE_PCD | PTE_PWT | PTE_P);
+   return (void *)current_base;
+   // panic("mmio_map_region not implemented");
 }

 static uintptr_t user_mem_check_addr;
```

> **Exercise 2**

> Read `boot_aps()` and `mp_main()` in `kern/init.c`, and the assembly
> code in `kern/mpentry.S`. Make sure you understand the control flow
> transfer during the bootstrap of APs. Then modify your
> implementation of `page_init()` in `kern/pmap.c` to avoid adding the
> page at `MPENTRY_PADDR` to the free list, so that we can safely copy
> and run AP bootstrap code at that physical address. Your code should
> pass the updated `check_page_free_list()` test (but might fail the
> updated `check_kern_pgdir()` test, which we will fix soon).

finished.

> **Question**

> 1.  Compare `kern/mpentry.S` side by side with
>     `boot/boot.S`. Bearing in mind that `kern/mpentry.S` is compiled
>     and linked to run above `KERNBASE` just like everything else in
>     the kernel, what is the purpose of macro `MPBOOTPHYS`? Why is it
>     necessary in `kern/mpentry.S` but not in `boot/boot.S`? In other
>     words, what could go wrong if it were omitted in
>     `kern/mpentry.S`? \ Hint: recall the differences between the
>     link address and the load address that we have discussed in Lab
>     1.

Calculate the load address of the pointer specified. Because the `mpentry.S` is loaded at a higher address unlike the `boot.S` which is loaded by BIOS, The address needs to be subtracted a certain bias in order to be accessed correctly.

> **Exercise 3**

> Modify `mem_init_mp()` (in `kern/pmap.c`) to map per-CPU stacks
> starting at `KSTACKTOP`, as shown in `inc/memlayout.h`. The size of
> each stack is `KSTKSIZE` bytes plus `KSTKGAP` bytes of unmapped
> guard pages. Your code should pass the new check in
> `check_kern_pgdir()`.

This maps the kernel stack for other CPU other than the boot CPU.

```diff
diff --git a/kern/pmap.c b/kern/pmap.c
index 3e4d96e..33d1e70 100644
--- a/kern/pmap.c
+++ b/kern/pmap.c
@@ -285,6 +285,16 @@ mem_init_mp(void)
    //     Permissions: kernel RW, user NONE
    //
    // LAB 4: Your code here:
+   int i;
+   for (i = 0; i < NCPU; ++i)
+   {
+       uintptr_t kstacktop_i = KSTACKTOP - i * (KSTKSIZE + KSTKGAP);
+       boot_map_region(kern_pgdir,
+                       kstacktop_i - KSTKSIZE,
+                       KSTKSIZE,
+                       PADDR(percpu_kstacks[i]),
+                       PTE_P|PTE_W);
+   }
 }

 // --------------------------------------------------------------
```

> **Exercise 4**

> The code in `trap_init_percpu()` (`kern/trap.c`) initializes the TSS
> and TSS descriptor for the BSP. It worked in Lab 3, but is incorrect
> when running on other CPUs. Change the code so that it can work on
> all CPUs. (Note: your new code should not use the global `ts`
> variable any more.)

This only require us to bind those trap handler to specific trap handler for each CPU.
```diff
diff --git a/kern/trap.c b/kern/trap.c
index 3eb79bb..3bdbfc7 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -131,17 +131,17 @@ trap_init_percpu(void)

    // Setup a TSS so that we get the right stack
    // when we trap to the kernel.
-   ts.ts_esp0 = KSTACKTOP;
-   ts.ts_ss0 = GD_KD;
+   thiscpu->cpu_ts.ts_esp0 = (uintptr_t)percpu_kstacks[thiscpu->cpu_id];
+   thiscpu->cpu_ts.ts_ss0 = GD_KD;

    // Initialize the TSS slot of the gdt.
-   gdt[GD_TSS0 >> 3] = SEG16(STS_T32A, (uint32_t) (&ts),
+   gdt[(GD_TSS0 >> 3) + thiscpu->cpu_id] = SEG16(STS_T32A, (uint32_t) (&thiscpu->cpu_ts),
                    sizeof(struct Taskstate) - 1, 0);
-   gdt[GD_TSS0 >> 3].sd_s = 0;
+   gdt[(GD_TSS0 >> 3) + thiscpu->cpu_id].sd_s = 0;

    // Load the TSS selector (like other segment selectors, the
    // bottom three bits are special; we leave them 0)
-   ltr(GD_TSS0);
+   ltr(GD_TSS0 + (thiscpu->cpu_id)*sizeof(struct Segdesc));

    // Load the IDT
    lidt(&idt_pd);
```

#### Locking

> **Exercise 5**

> Apply the big kernel lock as described above, by calling
> `lock_kernel()` and `unlock_kernel()` at the proper locations.

I just added all the kernel lock at the location specified above.

-   In `i386_init()`.
-   In `mp_main()`.
-   In `trap()`.
-   In `env_run()`.

```diff
diff --git a/kern/env.c b/kern/env.c
index 7b650f2..26ce5e7 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -553,6 +553,7 @@ env_run(struct Env *e)
        curenv->env_runs++;
        lcr3(PADDR(curenv->env_pgdir));
    }
+   unlock_kernel();
    env_pop_tf(&curenv->env_tf);

    panic("env_run not yet implemented");
diff --git a/kern/init.c b/kern/init.c
index 607e5ca..5a4f266 100644
--- a/kern/init.c
+++ b/kern/init.c
@@ -50,6 +50,7 @@ i386_init(void)

    // Acquire the big kernel lock before waking up APs
    // Your code here:
+   lock_kernel();

    // Starting non-boot CPUs
    boot_aps();
@@ -116,9 +117,9 @@ mp_main(void)
    // only one CPU can enter the scheduler at a time!
    //
    // Your code here:
-
+   lock_kernel();
+   sched_yield();
    // Remove this after you finish Exercise 4
-   for (;;);
 }

 /*
diff --git a/kern/trap.c b/kern/trap.c
index 3bdbfc7..0a6dd44 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -271,6 +271,9 @@ trap(struct Trapframe *tf)
        // Acquire the big kernel lock before doing any
        // serious kernel work.
        // LAB 4: Your code here.
+
+       lock_kernel();
+
        assert(curenv);

        // Garbage collect if current enviroment is a zombie
```

> **Question**

> 2. It seems that using the big kernel lock guarantees that only one
>    CPU can run the kernel code at a time. Why do we still need
>    separate kernel stacks for each CPU? Describe a scenario in which
>    using a shared kernel stack will go wrong, even with the
>    protection of the big kernel lock.

Kernel lock is only responsible for locking shared variable and data structure among processor. It does not guarantee that the conflict use of stack. If processors share same stack. The system call happens on multiple processor simultaneously will cause chaos on kernel stack. Futher more, there is actually no feasible way to ensure that stack is accessed exclusively as long as the lock in implemented in kernel.

> Challenge! Add a less trivial scheduling policy to the kernel, such as
> a fixed-priority scheduler that allows each environment to be assigned
> a priority and ensures that higher-priority environments are always
> chosen in preference to lower-priority environments.
> If you're feeling really adventurous, try implementing a Unix-style
> adjustable-priority scheduler or even a lottery or stride scheduler.
> (Look up "lottery scheduling" and "stride scheduling" in Google.)

> Write a test program or two that verifies that your scheduling algorithm is
> working correctly (i.e., the right environments get run in the right order).
> It may be easier to write these test programs once you have implemented
> fork() and IPC in parts B and C of this lab.

Add structure about `ticket` in `env.c` and `env.h`.

```diff
diff --git a/inc/env.h b/inc/env.h
index cda5008..5b1176a 100644
--- a/inc/env.h
+++ b/inc/env.h
@@ -29,6 +29,8 @@ typedef int32_t envid_t;
 #define NENV           (1 << LOG2NENV)
 #define ENVX(envid)        ((envid) & (NENV - 1))
 
+#define BASETICKETS 100
+
 // Values of env_status in struct Env
 enum {
    ENV_FREE = 0,
@@ -65,6 +67,17 @@ struct Env {
    uint32_t env_ipc_value;     // Data value sent to us
    envid_t env_ipc_from;       // envid of the sender
    int env_ipc_perm;       // Perm of page mapping received
+
+   // Ticket count
+   int32_t ticket_num;
 };
 
+// Ticket manipulation function
+
+void add_ticket(struct Env *e, int32_t t);
+
+void sub_ticket(struct Env *e, int32_t t);
+
+void remove_ticket(struct Env *e);
+
 #endif // !JOS_INC_ENV_H
diff --git a/kern/env.c b/kern/env.c
index 6746f30..7cdc366 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -18,6 +18,7 @@
 struct Env *envs = NULL;       // All environments
 static struct Env *env_free_list;  // Free environment list
                    // (linked by Env->env_link)
+int32_t ticket_sum = 0;
 
 #define ENVGENSHIFT    12      // >= LOGNENV
 
@@ -62,6 +63,25 @@ struct Pseudodesc gdt_pd = {
    sizeof(gdt) - 1, (unsigned long) gdt
 };
 
+// Ticket based scheduling
+
+void
+add_ticket(struct Env *e, int32_t t){
+   ticket_sum += t;
+   e->ticket_num += t;
+}
+
+void
+sub_ticket(struct Env *e, int32_t t){
+   ticket_sum -= t;
+   e->ticket_num -= t;
+}
+
+void
+remove_ticket(struct Env *e){
+   sub_ticket(e, e->ticket_num);
+}
+
 //
 // Converts an envid to an env pointer.
 // If checkperm is set, the specified environment must be either the
@@ -238,6 +258,10 @@ env_alloc(struct Env **newenv_store, envid_t parent_id)
    e->env_status = ENV_RUNNABLE;
    e->env_runs = 0;
 
+   // Give some tickets
+
+   add_ticket(e, BASETICKETS);
+
    // Clear out all the saved register state,
    // to prevent the register values
    // of a prior environment inhabiting this Env structure
@@ -481,6 +505,7 @@ env_destroy(struct Env *e)
    // it traps to the kernel.
    if (e->env_status == ENV_RUNNING && curenv != e) {
        e->env_status = ENV_DYING;
+       remove_ticket(e);
        return;
    }
 
@@ -558,5 +583,4 @@ env_run(struct Env *e)
    env_pop_tf(&curenv->env_tf);
 
    panic("env_run not yet implemented");
-}
-
+}
\ No newline at end of file
```

Changed scheduler to use ticket stored in `enc`.

```diff
diff --git a/kern/sched.c b/kern/sched.c
index ddad30a..43746e9 100644
--- a/kern/sched.c
+++ b/kern/sched.c
@@ -30,21 +30,31 @@ sched_yield(void)
 
    // LAB 4: Your code here.
 
-   int curenv_idx = curenv ? ENVX(curenv->env_id) : 0;
    int i;
+   int sum = 0;
+   extern int32_t ticket_sum;
+
+   static int random = 1;
+   random = (16807 * random);
+   random = random > 0 ? random: -random;
+   int32_t ticket_ran = random % ticket_sum;
+
    for (i = 0; i < NENV; ++i)
    {
-       int env_idx = ENVX(curenv_idx + i);
-       if (envs[env_idx].env_status == ENV_RUNNABLE)
+       struct Env* e = &envs[ENVX(i)];
+       if (e->env_status == ENV_RUNNABLE)
        {
-           env_run(&envs[env_idx]);
+           ticket_ran -= e->ticket_num;
+           if (ticket_ran <= 0)
+           {
+               env_run(e);
+           }
        }
    }
    if (curenv && curenv->env_status == ENV_RUNNING)
    {
        env_run(curenv);
    }
-
    // sched_halt never returns
    sched_halt();
 }
```

Changed `syscall.c` to dynamically alloc ticket to distribute ticket to those who need it.

```diff
diff --git a/kern/syscall.c b/kern/syscall.c
index 715512b..73573ae 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -92,6 +92,7 @@ sys_exofork(void)
        return result;
    newenv->env_tf = curenv->env_tf;
    newenv->env_tf.tf_regs.reg_eax = 0;
+   remove_ticket(newenv);
    newenv->env_status = ENV_NOT_RUNNABLE;
    return newenv->env_id;
 }
@@ -121,6 +122,11 @@ sys_env_set_status(envid_t envid, int status)
    if (envid2env(envid, &env, 1)){
        return -E_BAD_ENV;
    }
+   if (status == ENV_NOT_RUNNABLE) {
+       remove_ticket(env);
+   }else if ((env->env_status != ENV_RUNNABLE && env->env_status != ENV_RUNNING) && status == ENV_RUNNABLE) {
+       add_ticket(env, BASETICKETS);
+   }
    env->env_status = status;
    return 0;
 }
@@ -368,6 +374,7 @@ sys_ipc_try_send(envid_t envid, uint32_t value, void *srcva, unsigned perm)
    env->env_ipc_from = curenv->env_id;
    env->env_ipc_value = value;
    env->env_status = ENV_RUNNABLE;
+   add_ticket(env, BASETICKETS);
    return 0;
 }
 
@@ -398,6 +405,7 @@ sys_ipc_recv(void *dstva)
        curenv->env_ipc_dstva = (void *)0xFFFFFFFF;
    }
    curenv->env_status = ENV_NOT_RUNNABLE;
+   remove_ticket(curenv);
    curenv->env_tf.tf_regs.reg_eax = 0;
    sched_yield();
    panic("sys_ipc_recv not implemented");
```

### Round-Robin Scheduling

> **Exercise 6**

> Implement round-robin scheduling in `sched_yield()` as described
> above. Don't forget to modify `syscall()` to dispatch `sys_yield()`.

> Modify `kern/init.c` to create three (or more!) environments that
> all run the program `user/yield.c`. You should see the environments
> switch back and forth between each other five times before
> terminating, like this:

> ```lang-html
> ...
> Hello, I am environment 00001000.
> Hello, I am environment 00001001.
> Hello, I am environment 00001002.
> Back in environment 00001000, iteration 0.
> Back in environment 00001001, iteration 0.
> Back in environment 00001002, iteration 0.
> Back in environment 00001000, iteration 1.
> Back in environment 00001001, iteration 1.
> Back in environment 00001002, iteration 1.
> ...
> ```

```diff
diff --git a/kern/init.c b/kern/init.c
index 5a4f266..d647a39 100644
--- a/kern/init.c
+++ b/kern/init.c
@@ -60,7 +60,9 @@ i386_init(void)
    ENV_CREATE(TEST, ENV_TYPE_USER);
 #else
    // Touch all you want.
-   ENV_CREATE(user_primes, ENV_TYPE_USER);
+   ENV_CREATE(user_yield, ENV_TYPE_USER);
+   ENV_CREATE(user_yield, ENV_TYPE_USER);
+   ENV_CREATE(user_yield, ENV_TYPE_USER);
 #endif // TEST*

    // Schedule and run the first user environment!
diff --git a/kern/sched.c b/kern/sched.c
index fbd2790..ddad30a 100644
--- a/kern/sched.c
+++ b/kern/sched.c
@@ -30,6 +30,21 @@ sched_yield(void)

    // LAB 4: Your code here.

+   int curenv_idx = curenv ? ENVX(curenv->env_id) : 0;
+   int i;
+   for (i = 0; i < NENV; ++i)
+   {
+       int env_idx = ENVX(curenv_idx + i);
+       if (envs[env_idx].env_status == ENV_RUNNABLE)
+       {
+           env_run(&envs[env_idx]);
+       }
+   }
+   if (curenv && curenv->env_status == ENV_RUNNING)
+   {
+       env_run(curenv);
+   }
+
    // sched_halt never returns
    sched_halt();
 }
diff --git a/kern/syscall.c b/kern/syscall.c
index 9668e0f..59947c4 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -281,6 +281,9 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
        return sys_getenvid();
    case SYS_env_destroy:
        return sys_env_destroy((envid_t)a1);
+   case SYS_yield:
+       sys_yield();
+       return 0;
    default:
        return -E_NO_SYS;
    }
```

> **Question**

> 3.  In your implementation of `env_run()` you should have called
>     `lcr3()`. Before and after the call to `lcr3()`, your code makes
>     references (at least it should) to the variable `e`, the
>     argument to `env_run`. Upon loading the `%cr3` register, the
>     addressing context used by the MMU is instantly changed. But a
>     virtual address (namely `e`) has meaning relative to a given
>     address context--the address context specifies the physical
>     address to which the virtual address maps. Why can the pointer
>     `e` be dereferenced both before and after the addressing switch?

Because `e` is a reference to kernel address, this guarantee that the address is the same in kernel and user address space.

> 4.  Whenever the kernel switches from one environment to another, it
>     must ensure the old environment's registers are saved so they
>     can be restored properly later. Why? Where does this happen?

Because when the old enviroment is restored, the old environment should not be aware of the context switch, this means that the registers should be saved and restored. Some of the register (e.g. %eip, %cs) is saved by the processor interrupt routine, while other general register is saved by the kernel.

### System Calls for Environment Creation

> **Exercise 7**

> Implement the system calls described above in `kern/syscall.c`. You
> will need to use various functions in `kern/pmap.c` and
> `kern/env.c`, particularly `envid2env()`. For now, whenever you call
> `envid2env()`, pass 1 in the `checkperm` parameter. Be sure you
> check for any invalid system call arguments, returning `-E_INVAL` in
> that case. Test your JOS kernel with `user/dumbfork` and make sure
> it works before proceeding.

```diff
diff --git a/kern/env.c b/kern/env.c
index 26ce5e7..64e9d1f 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -123,7 +123,7 @@ env_init(void)

    env_free_list = NULL;

-   int i = NENV;
+   int i = NENV - 1;

    for (i; i >= 0; i--)
    {
diff --git a/kern/init.c b/kern/init.c
index d647a39..24206c1 100644
--- a/kern/init.c
+++ b/kern/init.c
@@ -60,9 +60,7 @@ i386_init(void)
    ENV_CREATE(TEST, ENV_TYPE_USER);
 #else
    // Touch all you want.
-   ENV_CREATE(user_yield, ENV_TYPE_USER);
-   ENV_CREATE(user_yield, ENV_TYPE_USER);
-   ENV_CREATE(user_yield, ENV_TYPE_USER);
+   ENV_CREATE(user_dumbfork, ENV_TYPE_USER);
 #endif // TEST*

    // Schedule and run the first user environment!
diff --git a/kern/syscall.c b/kern/syscall.c
index 59947c4..35917ef 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -85,7 +85,15 @@ sys_exofork(void)
    // will appear to return 0.

    // LAB 4: Your code here.
-   panic("sys_exofork not implemented");
+
+   int result;
+   struct Env * newenv;
+   if ((result = env_alloc(&newenv, curenv?curenv->env_id:0)))
+       return result;
+   newenv->env_tf = curenv->env_tf;
+   newenv->env_tf.tf_regs.reg_eax = 0;
+   newenv->env_status = ENV_NOT_RUNNABLE;
+   return newenv->env_id;
 }

 // Set envid's env_status to status, which must be ENV_RUNNABLE
@@ -105,7 +113,16 @@ sys_env_set_status(envid_t envid, int status)
    // envid's status.

    // LAB 4: Your code here.
-   panic("sys_env_set_status not implemented");
+   if (status != ENV_RUNNABLE && status != ENV_NOT_RUNNABLE)
+   {
+       return -E_INVAL;
+   }
+   struct Env * env;
+   if (envid2env(envid, &env, 1)){
+       return -E_BAD_ENV;
+   }
+   env->env_status = status;
+   return 0;
 }

 // Set the page fault upcall for 'envid' by modifying the corresponding struct
@@ -150,7 +167,31 @@ sys_page_alloc(envid_t envid, void *va, int perm)
    //   allocated!

    // LAB 4: Your code here.
-   panic("sys_page_alloc not implemented");
+   if (((perm & (PTE_U|PTE_P)) != (PTE_U|PTE_P)) ||
+       (perm & (~(PTE_SYSCALL))))
+   {
+       return -E_INVAL;
+   }
+   if (va != ROUNDUP(va, PGSIZE) || (uintptr_t)va >= UTOP)
+   {
+       return -E_INVAL;
+   }
+   struct Env * env;
+   if (envid2env(envid, &env, 1)){
+       return -E_BAD_ENV;
+   }
+   struct PageInfo * p = page_alloc(0);
+   if (p == NULL)
+   {
+       return -E_NO_MEM;
+   }
+   p->pp_ref++;
+   int result;
+   if ((result = page_insert(env->env_pgdir, p, va, perm)))
+   {
+       page_free(p);
+   }
+   return result;
 }

 // Map the page of memory at 'srcva' in srcenvid's address space
@@ -171,7 +212,7 @@ sys_page_alloc(envid_t envid, void *va, int perm)
 // -E_NO_MEM if there's no memory to allocate any necessary page tables.
 static int
 sys_page_map(envid_t srcenvid, void *srcva,
-        envid_t dstenvid, void *dstva, int perm)
+             envid_t dstenvid, void *dstva, int perm)
 {
    // Hint: This function is a wrapper around page_lookup() and
    //   page_insert() from kern/pmap.c.
@@ -181,7 +222,29 @@ sys_page_map(envid_t srcenvid, void *srcva,
    //   check the current permissions on the page.

    // LAB 4: Your code here.
-   panic("sys_page_map not implemented");
+   struct Env *srcenv, *dstenv;
+   if (envid2env(srcenvid, &srcenv, 1) ||
+       envid2env(dstenvid, &dstenv, 1)){
+       return -E_BAD_ENV;
+   }
+   if (srcva != ROUNDUP(srcva, PGSIZE) || (uintptr_t)srcva >= UTOP ||
+       dstva != ROUNDUP(dstva, PGSIZE) || (uintptr_t)dstva >= UTOP)
+   {
+       return -E_INVAL;
+   }
+   pte_t* pte;
+   struct PageInfo *p = page_lookup(srcenv->env_pgdir, srcva, &pte);
+   if (!p)
+   {
+       return -E_INVAL;
+   }
+   if (((perm & (PTE_U|PTE_P)) != (PTE_U|PTE_P)) ||
+       (perm & (~(PTE_SYSCALL))) ||
+       ((perm & PTE_W) & (*pte)) != (perm & PTE_W))
+   {
+       return -E_INVAL;
+   }
+   return page_insert(dstenv->env_pgdir, p, dstva, perm);
 }

 // Unmap the page of memory at 'va' in the address space of 'envid'.
@@ -197,7 +260,16 @@ sys_page_unmap(envid_t envid, void *va)
    // Hint: This function is a wrapper around page_remove().

    // LAB 4: Your code here.
-   panic("sys_page_unmap not implemented");
+   struct Env * env;
+   if (envid2env(envid, &env, 1)){
+       return -E_BAD_ENV;
+   }
+   if (va != ROUNDUP(va, PGSIZE) || (uintptr_t)va >= UTOP)
+   {
+       return -E_INVAL;
+   }
+   page_remove(env->env_pgdir, va);
+   return 0;
 }

 // Try to send 'value' to the target env 'envid'.
@@ -284,6 +356,17 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
    case SYS_yield:
        sys_yield();
        return 0;
+   case SYS_exofork:
+       return (int32_t)sys_exofork();
+   case SYS_env_set_status:
+       return (int32_t)sys_env_set_status((envid_t)a1, (int)a2);
+   case SYS_page_alloc:
+       return (int32_t)sys_page_alloc((envid_t)a1, (void*)a2, (int) a3);
+   case SYS_page_map:
+       return (int32_t)sys_page_map((envid_t)a1, (void*)a2,
+                                    (envid_t)a3, (void*)a4, (int)a5);
+   case SYS_page_unmap:
+       return (int32_t)sys_page_unmap((envid_t)a1, (void*)a2);
    default:
        return -E_NO_SYS;
    }
```

### User-level page fault handling

#### Setting the Page Fault Handler

> **Exercise 8**

> Implement the `sys_env_set_pgfault_upcall` system call. Be sure to
> enable permission checking when looking up the environment ID of the
> target environment, since this is a "dangerous" system call.

```diff
diff --git a/kern/syscall.c b/kern/syscall.c
index 35917ef..efe7f32 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -137,7 +137,12 @@ static int
 sys_env_set_pgfault_upcall(envid_t envid, void *func)
 {
    // LAB 4: Your code here.
-   panic("sys_env_set_pgfault_upcall not implemented");
+   struct Env * env;
+   if (envid2env(envid, &env, 1)){
+       return -E_BAD_ENV;
+   }
+   env->env_pgfault_upcall = func;
+   return 0;
 }

 // Allocate a page of memory and map it at 'va' with permission
@@ -361,12 +366,14 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
    case SYS_env_set_status:
        return (int32_t)sys_env_set_status((envid_t)a1, (int)a2);
    case SYS_page_alloc:
-       return (int32_t)sys_page_alloc((envid_t)a1, (void*)a2, (int) a3);
+       return (int32_t)sys_page_alloc((envid_t)a1, (void*)a2, (int)a3);
    case SYS_page_map:
        return (int32_t)sys_page_map((envid_t)a1, (void*)a2,
                                     (envid_t)a3, (void*)a4, (int)a5);
    case SYS_page_unmap:
        return (int32_t)sys_page_unmap((envid_t)a1, (void*)a2);
+   case SYS_env_set_pgfault_upcall:
+       return (int32_t)sys_env_set_pgfault_upcall((envid_t)a1, (void *)a2);
    default:
        return -E_NO_SYS;
    }
```

#### Invoking the User Page Fault Handler

> **Exercise 9**

> Implement the code in `page_fault_handler` in `kern/trap.c` required
> to dispatch page faults to the user-mode handler. Be sure to take
> appropriate precautions when writing into the exception stack.
> (What happens if the user environment runs out of space on the
> exception stack?)

```diff
diff --git a/kern/trap.c b/kern/trap.c
index 0a6dd44..8a1b811 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -357,7 +357,30 @@ page_fault_handler(struct Trapframe *tf)
    //   (the 'tf' variable points at 'curenv->env_tf').

    // LAB 4: Your code here.
+   if (curenv->env_pgfault_upcall)
+   {
+       uintptr_t cur_uxstacktop;
+       if (tf->tf_esp >= UXSTACKTOP - PGSIZE && tf->tf_esp < UXSTACKTOP)
+       {
+           cur_uxstacktop = tf->tf_esp - 4;
+       }
+       else
+       {
+           cur_uxstacktop = UXSTACKTOP;
+       }
+       struct UTrapframe *utf = (struct UTrapframe *)cur_uxstacktop - (sizeof(struct UTrapframe));
+
+       user_mem_assert(curenv, utf, (sizeof(struct UTrapframe)), PTE_U | PTE_W);

+       utf->utf_fault_va = fault_va;
+       utf->utf_err = tf->tf_err;
+       utf->utf_regs = tf->tf_regs;
+       utf->utf_eflags = tf->tf_eflags;
+       utf->utf_esp = tf->tf_esp;
+       tf->tf_esp = (uintptr_t)utf;
+       tf->tf_eip = (uintptr_t)curenv->env_pgfault_upcall;
+       env_run(curenv);
+   }
    // Destroy the environment that caused the fault.
    cprintf("[%08x] user fault va %08x ip %08x\n",
        curenv->env_id, fault_va, tf->tf_eip);
```

If the stack overflow happends in user exception is happened. This will trigger a call to `page_fault_handler` and overwriter user exception stack. There are two possible fix:
-    check in user space handler, raise a user panic when page fault at page below user exception stack.
-    check in kernel space, raise a kernel panic when page fault at page below user exception stack.

#### User-mode Page Fault Entrypoint

> **Exercise 10**

> Implement the `_pgfault_upcall` routine in `lib/pfentry.S`.  The
> interesting part is returning to the original point in the user code
> that caused the page fault. You'll return directly there, without
> going back through the kernel. The hard part is simultaneously
> switching stacks and re-loading the EIP.

> **Exercise 11**

> Finish `set_pgfault_handler()` in `lib/pgfault.c`.


```diff
diff --git a/kern/pmap.c b/kern/pmap.c
index 33d1e70..658c0c5 100644
--- a/kern/pmap.c
+++ b/kern/pmap.c
@@ -659,7 +659,7 @@ user_mem_check(struct Env *env, const void *va, size_t len, int perm)
 {
    // LAB 3: Your code here.
    uintptr_t i = (uintptr_t) ROUNDDOWN(va, PGSIZE);
-   for (i; i < (uintptr_t) ROUNDUP(va + len + 1, PGSIZE); i += PGSIZE)
+   for (i; i < (uintptr_t) ROUNDUP(va + len, PGSIZE); i += PGSIZE)
    {
        pte_t* pte = pgdir_walk(env->env_pgdir, (void*)i, 0);
        if(!pte || i >= ULIM || ((*pte) & perm) != perm){
diff --git a/kern/trap.c b/kern/trap.c
index 8a1b811..963506f 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -368,13 +368,12 @@ page_fault_handler(struct Trapframe *tf)
        {
            cur_uxstacktop = UXSTACKTOP;
        }
-       struct UTrapframe *utf = (struct UTrapframe *)cur_uxstacktop - (sizeof(struct UTrapframe));
-
+       struct UTrapframe *utf = (struct UTrapframe *)(cur_uxstacktop - (sizeof(struct UTrapframe)));
        user_mem_assert(curenv, utf, (sizeof(struct UTrapframe)), PTE_U | PTE_W);
-
        utf->utf_fault_va = fault_va;
        utf->utf_err = tf->tf_err;
        utf->utf_regs = tf->tf_regs;
+       utf->utf_eip = tf->tf_eip;
        utf->utf_eflags = tf->tf_eflags;
        utf->utf_esp = tf->tf_esp;
        tf->tf_esp = (uintptr_t)utf;
diff --git a/lib/pfentry.S b/lib/pfentry.S
index f40aeeb..ca0bc7c 100644
--- a/lib/pfentry.S
+++ b/lib/pfentry.S
@@ -66,17 +66,31 @@ _pgfault_upcall:
    //
    // LAB 4: Your code here.

+   addl $0x8, %esp
+   movl 0x20(%esp), %eax
+   subl $0x4, 0x28(%esp)
+   movl 0x28(%esp), %ebx
+   movl %eax, (%ebx)
+
    // Restore the trap-time registers.  After you do this, you
    // can no longer modify any general-purpose registers.
    // LAB 4: Your code here.

+   popal
+
    // Restore eflags from the stack.  After you do this, you can
    // no longer use arithmetic operations or anything else that
    // modifies eflags.
    // LAB 4: Your code here.
+   addl $0x4, %esp
+   popfl

    // Switch back to the adjusted trap-time stack.
    // LAB 4: Your code here.

+   popl %esp
+
    // Return to re-execute the instruction that faulted.
    // LAB 4: Your code here.
+
+   ret
\ No newline at end of file
diff --git a/lib/pgfault.c b/lib/pgfault.c
index a975518..13adce5 100644
--- a/lib/pgfault.c
+++ b/lib/pgfault.c
@@ -29,9 +29,14 @@ set_pgfault_handler(void (*handler)(struct UTrapframe *utf))
    if (_pgfault_handler == 0) {
        // First time through!
        // LAB 4: Your code here.
-       panic("set_pgfault_handler not implemented");
+       cprintf("started at %p\n", UXSTACKTOP - PGSIZE);
+       if (sys_page_alloc(thisenv->env_id, (void *)(UXSTACKTOP - PGSIZE), PTE_P | PTE_U | PTE_W))
+       {
+           panic("sys_page_alloc failed.");
+       }
    }
-
    // Save handler pointer for assembly to call.
    _pgfault_handler = handler;
+   if (sys_env_set_pgfault_upcall(thisenv->env_id, _pgfault_upcall) < 0)
+       panic("sys_env_set_pgfault_upcall failed");
 }
```

### Implementing Copy-on-Write Fork

> **Exercise 12**

> Implement `fork`, `duppage` and `pgfault` in `lib/fork.c`.

> Test your code with the `forktree` program. It should produce the
> following messages, with interspersed 'new env', 'free env', and
> 'exiting gracefully' messages. The messages may not appear in this
> order, and the environment IDs may be different.
>
> ```lang-html
> 1000: I am ''
> 1001: I am '0'
> 2000: I am '00'
> 2001: I am '000'
> 1002: I am '1'
> 3000: I am '11'
> 3001: I am '10'
> 4000: I am '100'
> 1003: I am '01'
> 5000: I am '010'
> 4001: I am '011'
> 2002: I am '110'
> 1004: I am '001'
> 1005: I am '111'
> 1006: I am '101'
> ```

A nasty fix.

```diff
diff --git a/kern/env.c b/kern/env.c
index 64e9d1f..a3dc4ba 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -551,8 +551,8 @@ env_run(struct Env *e)
        curenv = e;
        curenv->env_status = ENV_RUNNING;
        curenv->env_runs++;
-       lcr3(PADDR(curenv->env_pgdir));
    }
+   lcr3(PADDR(curenv->env_pgdir));
    unlock_kernel();
    env_pop_tf(&curenv->env_tf);
```

Check for permission. Prevent user mode malicious operation.

```diff
diff --git a/lib/fork.c b/lib/fork.c
index 61264da..b93b815 100644
--- a/lib/fork.c
+++ b/lib/fork.c
@@ -25,6 +25,13 @@ pgfault(struct UTrapframe *utf)
    //   (see <inc/memlayout.h>).

    // LAB 4: Your code here.
+   if (!((err & FEC_WR) &&
+         (uvpd[PDX(addr)] & PTE_P) &&
+         (uvpt[PGNUM(addr)] & PTE_P) &&
+         (uvpt[PGNUM(addr)] & PTE_COW)))
+   {
+       panic("not copy-on-write pgfault");
+   }

    // Allocate a new page, map it at a temporary location (PFTEMP),
    // copy the data from the old page to the new page, then move the new
@@ -34,9 +41,18 @@ pgfault(struct UTrapframe *utf)

    // LAB 4: Your code here.

-   panic("pgfault not implemented");
+   int PTE_NOCOW = PTE_SYSCALL & (~PTE_COW);
+   addr = ROUNDDOWN(addr, PGSIZE);
+   sys_page_alloc(0, PFTEMP, PTE_W | PTE_P | PTE_U);
+   memcpy(PFTEMP, addr, PGSIZE);
+   sys_page_map(0, PFTEMP,
+                0, addr,
+                (uvpt[PGNUM(addr)] & PTE_NOCOW) | PTE_W);
+   sys_page_unmap(0, PFTEMP);
+   return;
 }

+
 //
 // Map our virtual page pn (address pn*PGSIZE) into the target envid
 // at the same virtual address.  If the page is writable or copy-on-write,
@@ -54,7 +70,21 @@ duppage(envid_t envid, unsigned pn)
    int r;

    // LAB 4: Your code here.
-   panic("duppage not implemented");
+   if ((uvpt[pn] & PTE_COW) ||
+       (uvpt[pn] & PTE_W))
+   {
+       sys_page_map(0, PGADDR(0, pn, 0),
+                    envid, PGADDR(0, pn, 0),
+                    ((uvpt[pn] & PTE_SYSCALL) & (~PTE_W)) | PTE_COW);
+       sys_page_map(0, PGADDR(0, pn, 0),
+                    0, PGADDR(0, pn, 0),
+                    ((uvpt[pn] & PTE_SYSCALL) & (~PTE_W)) | PTE_COW);
+   }
+   else{
+       sys_page_map(0, PGADDR(0, pn, 0),
+                    envid, PGADDR(0, pn, 0),
+                    (uvpt[pn] & PTE_SYSCALL));
+   }
    return 0;
 }

@@ -78,7 +108,33 @@ envid_t
 fork(void)
 {
    // LAB 4: Your code here.
-   panic("fork not implemented");
+   set_pgfault_handler(pgfault);
+   envid_t child_envid = sys_exofork();
+   if (child_envid < 0)
+   {
+       panic("fork failed");
+   }
+   if (child_envid == 0)
+   {
+       set_pgfault_handler(pgfault);
+       thisenv = &envs[ENVX(sys_getenvid())];
+       return 0;
+   }
+   int i;
+   for (i = 0; i < USTACKTOP; i += PGSIZE)
+   {
+       if ((uvpd[PDX(i)] & PTE_P) &&
+           (uvpt[PGNUM(i)] & PTE_P) &&
+           (uvpt[PGNUM(i)] & PTE_U))
+       {
+           duppage(child_envid, PGNUM(i));
+       }
+   }
+   extern void _pgfault_upcall();
+   sys_page_alloc(child_envid, (void *)(0xeebff000), PTE_U|PTE_W|PTE_P);
+   sys_env_set_pgfault_upcall(child_envid, _pgfault_upcall);
+   sys_env_set_status(child_envid, ENV_RUNNABLE);
+   return child_envid;
 }

 // Challenge!
diff --git a/lib/pgfault.c b/lib/pgfault.c
index 13adce5..d1b4d6f 100644
--- a/lib/pgfault.c
+++ b/lib/pgfault.c
@@ -30,13 +30,13 @@ set_pgfault_handler(void (*handler)(struct UTrapframe *utf))
        // First time through!
        // LAB 4: Your code here.
        cprintf("started at %p\n", UXSTACKTOP - PGSIZE);
-       if (sys_page_alloc(thisenv->env_id, (void *)(UXSTACKTOP - PGSIZE), PTE_P | PTE_U | PTE_W))
+       if (sys_page_alloc(0, (void *)(UXSTACKTOP - PGSIZE), PTE_P | PTE_U | PTE_W))
        {
            panic("sys_page_alloc failed.");
        }
    }
    // Save handler pointer for assembly to call.
    _pgfault_handler = handler;
-   if (sys_env_set_pgfault_upcall(thisenv->env_id, _pgfault_upcall) < 0)
+   if (sys_env_set_pgfault_upcall(0, _pgfault_upcall) < 0)
        panic("sys_env_set_pgfault_upcall failed");
 }
```

> Challenge! Implement a shared-memory fork() called sfork(). This version
> should have the parent and child share all their memory pages (so writes in
> one environment appear in the other) except for pages in the stack area,
> which should be treated in the usual copy-on-write manner. Modify
> user/forktree.c to use sfork() instead of regular fork(). Also, once you
> have finished implementing IPC in part C, use your sfork() to run
> user/pingpongs. You will have to find a new way to provide the
> functionality of the global thisenv pointer.

Modified `thisenv` to a macro. Added `sfork`.

```diff
diff --git a/inc/lib.h b/inc/lib.h
index 2d3c26b..5907499 100644
--- a/inc/lib.h
+++ b/inc/lib.h
@@ -25,7 +25,8 @@ void  umain(int argc, char **argv);
 
 // libmain.c or entry.S
 extern const char *binaryname;
-extern const volatile struct Env *thisenv;
+// extern const volatile struct Env *thisenv;
+#define thisenv (&envs[ENVX(sys_getenvid())])
 extern const volatile struct Env envs[NENV];
 extern const volatile struct PageInfo pages[];

diff --git a/lib/fork.c b/lib/fork.c
index b93b815..1dd99e9 100644
--- a/lib/fork.c
+++ b/lib/fork.c
@@ -117,7 +117,7 @@ fork(void)
    if (child_envid == 0)
    {
        set_pgfault_handler(pgfault);
-       thisenv = &envs[ENVX(sys_getenvid())];
+       // thisenv = &envs[ENVX(sys_getenvid())];
        return 0;
    }
    int i;
@@ -137,10 +137,87 @@ fork(void)
    return child_envid;
 }
 
+//
+// Map our virtual page pn (address pn*PGSIZE) into the target envid
+// at the same virtual address.  If the page is writable or copy-on-write,
+// the new mapping must be created copy-on-write, and then our mapping must be
+// marked copy-on-write as well.  (Exercise: Why do we need to mark ours
+// copy-on-write again if it was already copy-on-write at the beginning of
+// this function?)
+//
+// Returns: 0 on success, < 0 on error.
+// It is also OK to panic on error.
+//
+static int
+sduppage(envid_t envid, unsigned pn)
+{
+   int r;
+
+   // LAB 4: Your code here.
+   sys_page_map(0, PGADDR(0, pn, 0),
+                    envid, PGADDR(0, pn, 0),
+                    (((uvpt[pn] & PTE_SYSCALL))));
+   return 0;
+}
+
 // Challenge!
 int
 sfork(void)
 {
-   panic("sfork not implemented");
-   return -E_INVAL;
+   // LAB 4: Your code here.
+   set_pgfault_handler(pgfault);
+   envid_t child_envid = sys_exofork();
+   if (child_envid < 0)
+   {
+       panic("fork failed");
+   }
+   if (child_envid == 0)
+   {
+       set_pgfault_handler(pgfault);
+       // thisenv = &envs[ENVX(sys_getenvid())];
+       return 0;
+   }
+   uintptr_t i;
+   for (i = USTACKTOP - PGSIZE; i >= UTEXT; i -= PGSIZE)
+   {
+       if ((uvpd[PDX(i)] & PTE_P) &&
+           (uvpt[PGNUM(i)] & PTE_P) &&
+           (uvpt[PGNUM(i)] & PTE_U))
+       {
+           cprintf("fork:%x\n", i);
+           duppage(child_envid, PGNUM(i));
+       }
+       else
+       {
+           break;
+       }
+   }
+   cprintf("next\n");
+   for (i; i > 0; i -= PGSIZE)
+   {
+       if ((uvpd[PDX(i)] & PTE_P) &&
+           (uvpt[PGNUM(i)] & PTE_P) &&
+           (uvpt[PGNUM(i)] & PTE_U))
+       {
+           cprintf("fork:%x\n", i);
+           sduppage(child_envid, PGNUM(i));
+       }
+   }
+   cprintf("next\n");
+   // for (i = 0; i < USTACKTOP; i += PGSIZE)
+   // {
+   //  if ((uvpd[PDX(i)] & PTE_P) &&
+   //      (uvpt[PGNUM(i)] & PTE_P) &&
+   //      (uvpt[PGNUM(i)] & PTE_U))
+   //  {
+   //      cprintf("fork:%d\n", i);
+   //      duppage(child_envid, PGNUM(i));
+   //  }
+   // }
+   cprintf("sfork end\n");
+   extern void _pgfault_upcall();
+   sys_page_alloc(child_envid, (void *)(0xeebff000), PTE_U|PTE_W|PTE_P);
+   sys_env_set_pgfault_upcall(child_envid, _pgfault_upcall);
+   sys_env_set_status(child_envid, ENV_RUNNABLE);
+   return child_envid;
 }
diff --git a/lib/ipc.c b/lib/ipc.c
index f77f9f0..d741aa8 100644
--- a/lib/ipc.c
+++ b/lib/ipc.c
@@ -39,6 +39,7 @@ ipc_recv(envid_t *from_env_store, void *pg, int *perm_store)
    }
    if (from_env_store)
    {
+       cprintf("thisenv->env_ipc_from = %d\n", thisenv->env_ipc_from);
        *from_env_store = thisenv->env_ipc_from;
    }
    return thisenv->env_ipc_value;
diff --git a/lib/libmain.c b/lib/libmain.c
index 17ec5eb..9b71e08 100644
--- a/lib/libmain.c
+++ b/lib/libmain.c
@@ -5,7 +5,7 @@
 
 extern void umain(int argc, char **argv);
 
-const volatile struct Env *thisenv;
+// const volatile struct Env *thisenv;
 const char *binaryname = "<unknown>";
 
 void
@@ -13,7 +13,7 @@ libmain(int argc, char **argv)
 {
    // set thisenv to point at our Env structure in envs[].
    // LAB 3: Your code here.
-   thisenv = (struct Env *) envs + ENVX(sys_getenvid());
+   // thisenv = (struct Env *) envs + ENVX(sys_getenvid());
 
    // save the name of the program so that panic() can use it
    if (argc > 0)
diff --git a/user/dumbfork.c b/user/dumbfork.c
index e5e433c..254a643 100644
--- a/user/dumbfork.c
+++ b/user/dumbfork.c
@@ -58,7 +58,7 @@ dumbfork(void)
        // The copied value of the global variable 'thisenv'
        // is no longer valid (it refers to the parent!).
        // Fix it and return 0.
-       thisenv = &envs[ENVX(sys_getenvid())];
+       // thisenv = &envs[ENVX(sys_getenvid())];
        return 0;
    }
 
diff --git a/user/pingpongs.c b/user/pingpongs.c
index 42f1bb1..30dcedd 100644
--- a/user/pingpongs.c
+++ b/user/pingpongs.c
@@ -20,14 +20,16 @@ umain(int argc, char **argv)
    }
 
    while (1) {
+       cprintf("I'm %x, value is %x\n", sys_getenvid(), val);
        ipc_recv(&who, 0, 0);
        cprintf("%x got %d from %x (thisenv is %p %x)\n", sys_getenvid(), val, who, thisenv, thisenv->env_id);
        if (val == 10)
            return;
        ++val;
+       cprintf("send 0 from %x to %x\n", sys_getenvid(), who);
        ipc_send(who, 0, 0, 0);
        if (val == 10)
            return;
    }
-
+   cprintf("exit");
 }
```

### Clock Interrupts and Preemption

#### Interrupt discipline

> **Exercise 13**

>  Modify `kern/trapentry.S` and `kern/trap.c` to initialize the
> appropriate entries in the IDT and provide handlers for IRQs 0
> through 15. Then modify the code in `env_alloc()` in `kern/env.c` to
> ensure that user environments are always run with interrupts
> enabled.

> The processor never pushes an error code or checks the Descriptor
> Privilege Level (DPL) of the IDT entry when invoking a hardware
> interrupt handler. You might want to re-read section 9.2 of the
> [80386 Reference Manual](../../readings/i386/toc.htm), or section
> 5.8 of the [IA-32 Intel Architecture Software Developer's Manual,
> Volume 3](../../readings/ia32/IA32-3A.pdf), at this time.

> After doing this exercise, if you run your kernel with any test
> program that runs for a non-trivial length of time (e.g., `spin`),
> you should see the kernel print trap frames for hardware
> interrupts. While interrupts are now enabled in the processor, JOS
> isn't yet handling them, so you should see it misattribute each
> interrupt to the currently running user environment and destroy
> it. Eventually it should run out of environments to destroy and drop
> into the monitor.

Luckily, `env_alloc()` is already implemented correctly.

```diff
diff --git a/kern/env.c b/kern/env.c
index a3dc4ba..6746f30 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -260,7 +260,8 @@ env_alloc(struct Env **newenv_store, envid_t parent_id)
    // You will set e->env_tf.tf_eip later.

    // Enable interrupts while in user mode.
-   // LAB 4: Your code here.
+   // LAB 4: Your code here
+   e->env_tf.tf_eflags |= FL_IF;

    // Clear the page fault handler until user installs one.
    e->env_pgfault_upcall = 0;
```

#### Handling Clock Interrupts

> **Exercise 14**

> Modify the kernel's `trap_dispatch()` function so that it calls
> `sched_yield()` to find and run a different environment whenever a
> clock interrupt takes place.

> You should now be able to get the `user/spin` test to work: the
> parent environment should fork off the child, `sys_yield()` to it a
> couple times but in each case regain control of the CPU after one
> time slice, and finally kill the child environment and terminate
> gracefully.

```diff
diff --git a/kern/trap.c b/kern/trap.c
index 963506f..c3f53f8 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -77,7 +77,7 @@ trap_init(void)
    // LAB 3: Your code here.

    // int i = 0;
-   // for ( ; i < 16 ; i++) {
+   // for ( ; i < 32 ; i++) {
    //  SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
    // }

@@ -86,10 +86,11 @@ trap_init(void)
    // SETGATE(idt[T_SYSCALL], 0, GD_KT, trap_handlers[T_SYSCALL], 3);

      int i = 0;
-  for (; i < 32; ++i) {
-   SETGATE(idt[i], 1, GD_KT, trap_handlers[i], 0);
+  for (; i < 16; ++i) {
+   SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
   }
   SETGATE(idt[T_NMI], 0, GD_KT, trap_handlers[T_NMI], 0);
+  SETGATE(idt[IRQ_OFFSET + IRQ_TIMER], 0, GD_KT, trap_handlers[IRQ_OFFSET + IRQ_TIMER], 0);

   for (; i < 48 ; ++i) {
    SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
@@ -209,10 +210,6 @@ trap_dispatch(struct Trapframe *tf)
        return;
    }

-   // Handle clock interrupts. Don't forget to acknowledge the
-   // interrupt using lapic_eoi() before calling the scheduler!
-   // LAB 4: Your code here.
-
    if(tf->tf_trapno == T_PGFLT){
        page_fault_handler(tf);
        return;
@@ -234,6 +231,17 @@ trap_dispatch(struct Trapframe *tf)
        return ;
    }

+   // Handle clock interrupts. Don't forget to acknowledge the
+   // interrupt using lapic_eoi() before calling the scheduler!
+   // LAB 4: Your code here.
+
+   if (tf->tf_trapno == IRQ_OFFSET + IRQ_TIMER)
+   {
+        lapic_eoi();
+        sched_yield();
+        return;
+   }
+

    // Unexpected trap: The user process or the kernel has a bug.
    print_trapframe(tf);
```

### Inter-Process communication (IPC)

#### Implementing IPC

> **Exercise 15** Implement `sys_ipc_recv` and `sys_ipc_try_send` in
> `kern/syscall.c`. Read the comments on both before implementing
> them, since they have to work together. When you call `envid2env` in
> these routines, you should set the `checkperm` flag to 0, meaning
> that any environment is allowed to send IPC messages to any other
> environment, and the kernel does no special permission checking
> other than verifying that the target envid is valid.

> Then implement the `ipc_recv` and `ipc_send` functions in
> `lib/ipc.c`.

> Use the `user/pingpong` and `user/primes` functions to test your IPC
> mechanism. You might find it interesting to read `user/primes.c` to
> see all the forking and IPC going on behind the scenes.


Implement send and receive in kerenl mode, most of which is permission checking.
```diff
diff --git a/kern/syscall.c b/kern/syscall.c
index efe7f32..715512b 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -319,7 +319,56 @@ static int
 sys_ipc_try_send(envid_t envid, uint32_t value, void *srcva, unsigned perm)
 {
    // LAB 4: Your code here.
-   panic("sys_ipc_try_send not implemented");
+   struct Env *env;
+   if (envid2env(envid, &env, 0))
+   {
+       return -E_BAD_ENV;
+   }
+   if (!env->env_ipc_recving)
+   {
+       return -E_IPC_NOT_RECV;
+   }
+   if ((uintptr_t)srcva < UTOP)
+   {
+       if (ROUNDUP(srcva, PGSIZE) == srcva && (perm & PTE_SYSCALL) == perm )
+       {
+           struct PageInfo * page;
+           pte_t * pte;
+           if ((page = page_lookup(curenv->env_pgdir, srcva, &pte)))
+           {
+               if (!(perm & PTE_W) || (*pte & PTE_W))
+               {
+                   // FIXME: How to determine whether the target process allow a addreas?
+                   if((uintptr_t)env->env_ipc_dstva < UTOP && page_insert(env->env_pgdir, page, env->env_ipc_dstva, perm))
+                   {
+                       return -E_NO_MEM;
+                   }
+                   env->env_ipc_perm = perm;
+               }
+               else
+               {
+                   return -E_INVAL;
+               }
+           }
+           else
+           {
+               return -E_INVAL;
+           }
+       }
+       else
+       {
+           return -E_INVAL;
+       }
+   }
+   else
+   {
+       env->env_ipc_perm = 0;
+   }
+   env->env_ipc_recving = false;
+   env->env_ipc_from = curenv->env_id;
+   env->env_ipc_value = value;
+   env->env_status = ENV_RUNNABLE;
+   return 0;
 }

 // Block until a value is ready.  Record that you want to receive
@@ -337,6 +386,20 @@ static int
 sys_ipc_recv(void *dstva)
 {
    // LAB 4: Your code here.
+   curenv->env_ipc_recving = true;
+   if ((uintptr_t)dstva < UTOP)
+   {
+       if (ROUNDUP(dstva, PGSIZE) != dstva)
+       {
+           return -E_INVAL;
+       }
+       curenv->env_ipc_dstva = dstva;
+   }else{
+       curenv->env_ipc_dstva = (void *)0xFFFFFFFF;
+   }
+   curenv->env_status = ENV_NOT_RUNNABLE;
+   curenv->env_tf.tf_regs.reg_eax = 0;
+   sched_yield();
    panic("sys_ipc_recv not implemented");
    return 0;
 }
@@ -374,6 +437,10 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
        return (int32_t)sys_page_unmap((envid_t)a1, (void*)a2);
    case SYS_env_set_pgfault_upcall:
        return (int32_t)sys_env_set_pgfault_upcall((envid_t)a1, (void *)a2);
+   case SYS_ipc_try_send:
+       return (int32_t)sys_ipc_try_send((envid_t)a1, (uint32_t)a2, (void *)a3, (unsigned)a4);
+   case SYS_ipc_recv:
+       return (int32_t)sys_ipc_recv((void *)a1);
    default:
        return -E_NO_SYS;
    }
```

All the important things is done here(, which is nothing).

```diff
diff --git a/lib/ipc.c b/lib/ipc.c
index 2e222b9..f77f9f0 100644
--- a/lib/ipc.c
+++ b/lib/ipc.c
@@ -23,8 +23,25 @@ int32_t
 ipc_recv(envid_t *from_env_store, void *pg, int *perm_store)
 {
    // LAB 4: Your code here.
-   panic("ipc_recv not implemented");
-   return 0;
+   if (!pg)
+   {
+       pg = (void *)0xFFFFFFFF;
+   }
+   if (sys_ipc_recv(pg))
+   {
+       *from_env_store = 0;
+       *perm_store = 0;
+       return -E_INVAL;
+   }
+   if (perm_store)
+   {
+       *perm_store = thisenv->env_ipc_perm;
+   }
+   if (from_env_store)
+   {
+       *from_env_store = thisenv->env_ipc_from;
+   }
+   return thisenv->env_ipc_value;
 }

 // Send 'val' (and 'pg' with 'perm', if 'pg' is nonnull) to 'toenv'.
@@ -39,7 +56,14 @@ void
 ipc_send(envid_t to_env, uint32_t val, void *pg, int perm)
 {
    // LAB 4: Your code here.
-   panic("ipc_send not implemented");
+   int result;
+   while((result = sys_ipc_try_send(to_env, val, pg, perm)) == -E_IPC_NOT_RECV) {
+       sys_yield();
+   }
+   if (result)
+   {
+       panic("ipc_send: %e", result);
+   }
 }

 // Find the first environment of the given type.  We'll use this to
```
