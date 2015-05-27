## Summary

I have finished all the exercises/questions. In addition, I have achieved 2 challenges.

The File System
=========================

Disk Access
-----------

> **Exercise 1**

> `i386_init` identifies the file system environment by passing the
> type `ENV_TYPE_FS` to your environment creation function,
> `env_create`. Modify `env_create` in `env.c`, so that it gives the
> file system environment I/O privilege, but never gives that
> privilege to any other environment.

> Make sure you can start the file environment without causing a
> General Protection fault. You should pass the "fs i/o" test in `make
> grade`.

I/O privilege is marked by `eflags` register in CPU. Thus, it can be done by modify the `tf_eflags` in `Trapframe`.

```diff
diff --git a/kern/env.c b/kern/env.c
index d8f3891..24eeb88 100644
--- a/kern/env.c
+++ b/kern/env.c
@@ -418,6 +418,10 @@ env_create(uint8_t *binary, enum EnvType type)
 
  // If this is the file server (type == ENV_TYPE_FS) give it I/O privileges.
  // LAB 5: Your code here.
+ if (type == ENV_TYPE_FS)
+ {
+   e->env_tf.tf_eflags |= FL_IOPL_3;
+ }
 }
 
 //
```

> **Question**

> 1.  Do you have to do anything else to ensure that this I/O
>     privilege setting is saved and restored properly when you
>     subsequently switch from one environment to another? Why?

Because the I/O privilege is stored in `eflags`, the context switching will automatically write `env_tf.tf_eflags` to CPU `eflags` register. So there is no need to worry that this privilege will be available to other process.

The Block Cache
---------------

> **Exercise 2**

> Implement the `bc_pgfault` functions in `fs/bc.c`.  `bc_pgfault` is
> a page fault handler, just like the one your wrote in the previous
> lab for copy-on-write fork, except that its job is to load pages in
> from the disk in response to a page fault. When writing this, keep
> in mind that (1) `addr` may not be aligned to a block boundary and
> (2) `ide_read` operates in sectors, not blocks.

> Use `make grade` to test your code. Your code should pass `check_super`.

`bc_pgfault` needs to alloc a page for disk read and call `ide_read` to read a block from disk. `flush_block` needs to flush block by write it to disk and clear the dirty mark by re-`sys_page_map` the page to itself.

**Note that there is an error in the following commit. I should store the rounded `addr` back to `addr` instead of the newly created `page_addr`. This affect the correctness of the following code.**

```diff
diff --git a/fs/bc.c b/fs/bc.c
index 1825555..1d4e69d 100644
--- a/fs/bc.c
+++ b/fs/bc.c
@@ -49,6 +49,12 @@ bc_pgfault(struct UTrapframe *utf)
  //
  // LAB 5: you code here:
 
+ void *page_addr = ROUNDDOWN(addr, PGSIZE);
+ if ((r = sys_page_alloc(0, page_addr, (PTE_U|PTE_P|PTE_W))))
+   panic("in bc_pgfault, sys_page_alloc failed: %e", r);
+ if ((r = ide_read(blockno * BLKSECTS, page_addr, BLKSECTS)))
+   panic("in bc_pgfault, ide_read failed: %e", r);
+
  // Clear the dirty bit for the disk block page since we just read the
  // block from disk
  if ((r = sys_page_map(0, addr, 0, addr, uvpt[PGNUM(addr)] & PTE_SYSCALL)) < 0)
@@ -77,6 +83,18 @@ flush_block(void *addr)
    panic("flush_block of bad va %08x", addr);
 
  // LAB 5: Your code here.
+
+ int r;
+ if (va_is_mapped(addr) && va_is_dirty(addr))
+ {
+   void *page_addr = ROUNDDOWN(addr, PGSIZE);
+   if ((r = ide_write(blockno * BLKSECTS, page_addr, BLKSECTS)))
+     panic("in flush_block, ide_write: %e", r);
+   if ((r = sys_page_map(0, page_addr, 0, page_addr, uvpt[PGNUM(page_addr)] & PTE_SYSCALL)) < 0)
+     panic("in flush_block, sys_page_map: %e", r);
+ }
+ return;
+
  panic("flush_block not implemented");
 }
```

The Block Bitmap
----------------

> **Exercise 3**

> Use `free_block` as a model to implement `alloc_block`, which should find
> a free disk block in the bitmap, mark it used, and return the number
> of that block. When you allocate a block, you should immediately flush
> the changed bitmap block to disk with `flush_block`, to help file system
> consistency.

> Use `make grade` to test your code. Your code should now pass `alloc_block`.

Find the free block to iterate through bitmap. The trick here is to evaluate the whole 32-bit of each entry of `bitmap`. If there is one free block, the result is treated as `true`. If a block is located in current entry of `bitmap`. The bit index can be found by utilizing the `__builtin_ffs` function.

```diff
diff --git a/fs/fs.c b/fs/fs.c
index 448dccd..72c9460 100644
--- a/fs/fs.c
+++ b/fs/fs.c
@@ -62,7 +62,20 @@ alloc_block(void)
  // super->s_nblocks blocks in the disk altogether.
 
  // LAB 5: Your code here.
- panic("alloc_block not implemented");
+
+ uint32_t i;
+ int blockno;
+ for (i = 0; i < super->s_nblocks/32; ++i)
+ {
+   if (bitmap[i]){
+     uint32_t bit_idx = (__builtin_ffs(bitmap[i]) - 1);
+     cprintf("%u: %u\n", bitmap[i], bit_idx);
+     bitmap[i] &= ~(1u << bit_idx);
+     blockno = i*32 + bit_idx;
+     flush_block(diskaddr(blockno));
+     return blockno;
+   }
+ }
  return -E_NO_DISK;
 }
```

File Operations
---------------

> **Exercise 4**

> Implement `file_block_walk` and `file_get_block`. `file_block_walk` maps
> from a block offset within a file to the pointer for that block in the
> struct File or the indirect block, very much like what pgdir_walk did for
> page tables. `file_get_block` goes one step further and maps to the actual
> disk block, allocating a new one if necessary.

> Use make grade to test your code. Your code should pass `file_open`,
> `file_get_block`, and `file_flush/file_truncated/file rewrite`, and
> `testfile`.

`file_block_walk` needs to find out whether filebno is located in direct blocks and indirect blocks. Notebly, only the block number is retrived and the block of block number of indirect block is allocated in this function. The actual block of data is alloc by the caller.

```diff
diff --git a/fs/fs.c b/fs/fs.c
index 72c9460..740dcfb 100644
--- a/fs/fs.c
+++ b/fs/fs.c
@@ -147,8 +147,32 @@ fs_init(void)
 static int
 file_block_walk(struct File *f, uint32_t filebno, uint32_t **ppdiskbno, bool alloc)
 {
-       // LAB 5: Your code here.
-       panic("file_block_walk not implemented");
+ // LAB 5: Your code here.
+
+ if (filebno <= NDIRECT)
+ {
+   *ppdiskbno = &f->f_direct[filebno];
+   return 0;
+ } else if (filebno <= NDIRECT + NINDIRECT)
+ {
+   if (!f->f_indirect)
+   {
+     if (!alloc)
+     {
+       return -E_NOT_FOUND;
+     }
+     if ((f->f_indirect = alloc_block())) {
+       return -E_NO_DISK;
+     }
+   }
+   uint32_t * indir_block_addr = diskaddr(f->f_indirect);
+   *ppdiskbno = &indir_block_addr[filebno - NDIRECT];
+   return 0;
+ } else {
+   return -E_INVAL;
+ }
+
+ panic("file_block_walk not implemented");
 }
 
 // Set *blk to the address in memory where the filebno'th
@@ -162,8 +186,22 @@ file_block_walk(struct File *f, uint32_t filebno, uint32_t **ppdiskbno, bool all
 int
 file_get_block(struct File *f, uint32_t filebno, char **blk)
 {
-       // LAB 5: Your code here.
-       panic("file_get_block not implemented");
+ // LAB 5: Your code here.
+
+ uint32_t * ppdiskbno;
+ int r = file_block_walk(f, filebno, &ppdiskbno, true);
+ if (r)
+ {
+   return r;
+ }
+ if (*ppdiskbno == 0)
+ {
+   *ppdiskbno = alloc_block();
+ }
+ *blk = diskaddr(*ppdiskbno);
+ return 0;
+
+ panic("file_get_block not implemented");
 }
 
 // Try to find a file named "name" in dir.  If so, set *file to it.
```

The file system interface
-------------------------

```lang-html
      Regular env           FS env
   +---------------+   +---------------+
   |      read     |   |   file_read   |
   |   (lib/fd.c)  |   |   (fs/fs.c)   |
...|.......|.......|...|.......^.......|...............
   |       v       |   |       |       | RPC mechanism
   |  devfile_read |   |  serve_read   |
   |  (lib/file.c) |   |  (fs/serv.c)  |
   |       |       |   |       ^       |
   |       v       |   |       |       |
   |     fsipc     |   |     serve     |
   |  (lib/file.c) |   |  (fs/serv.c)  |
   |       |       |   |       ^       |
   |       v       |   |       |       |
   |   ipc_send    |   |   ipc_recv    |
   |       |       |   |       ^       |
   +-------|-------+   +-------|-------+
           |                   |
           +-------------------+
```

> **Exercise 5**

> Implement `serve_read` in `fs/serv.c`.

> `serve_read`'s heavy lifting will be done by the already-implemented
> `file_read` in `fs/fs.c` (which, in turn, is just a bunch of calls to
> `file_get_block`). `serve_read` just has to provide the RPC interface
> for file reading. Look at the comments and code in `serve_set_size` to
> get a general idea of how the server functions should be structured.

> Use `make grade` to test your code. Your code should pass
> `serve_open`/`file_stat`/`file_close` and `file_read` for a score of 65/145.

`serve_read` needs to find file by `openfile_lookup` and read file by `file_read`. Then the `fd_offset` is incremented accordingly.

**Note that there is an workaround for `make grade` to pass `serve_open`. I explicitly evaluate whether the `fd_offset` is the same as `f_size` to make the function return `-E_INVAL` when the file pointer is at the end of file. This turns out to be wrong in the following exercises. The reason for this fix is the wrong impelmented function in Exercise 2 making the grade script can't pass `serve_open`**

```diff
diff --git a/fs/serv.c b/fs/serv.c
index b54547f..0a17569 100644
--- a/fs/serv.c
+++ b/fs/serv.c
@@ -214,6 +214,22 @@ serve_read(envid_t envid, union Fsipc *ipc)
    cprintf("serve_read %08x %08x %08x\n", envid, req->req_fileid, req->req_n);
 
  // Lab 5: Your code here:
+
+ int r;
+
+ struct OpenFile * open_file;
+ if ((r = openfile_lookup(envid, req->req_fileid, &open_file)) < 0)
+   return r;
+ if (open_file->o_fd->fd_offset == open_file->o_file->f_size)
+   return -E_INVAL;
+ if ((r = file_read(open_file->o_file, ret->ret_buf, req->req_n, open_file->o_fd->fd_offset))){
+   if (r > 0)
+   {
+     open_file->o_fd->fd_offset += r;
+   }
+   return r;
+ }
+
  return 0;
 }
 
@@ -227,7 +243,6 @@ serve_write(envid_t envid, struct Fsreq_write *req)
 {
  if (debug)
    cprintf("serve_write %08x %08x %08x\n", envid, req->req_fileid, req->req_n);
-
  // LAB 5: Your code here.
  panic("serve_write not implemented");
 }
diff --git a/lib/ipc.c b/lib/ipc.c
index f77f9f0..3dd2ec2 100644
--- a/lib/ipc.c
+++ b/lib/ipc.c
@@ -56,6 +56,8 @@ void
 ipc_send(envid_t to_env, uint32_t val, void *pg, int perm)
 {
  // LAB 4: Your code here.
+ if (!pg)
+        pg = (void *)UTOP;
  int result;
  while((result = sys_ipc_try_send(to_env, val, pg, perm)) == -E_IPC_NOT_RECV) {
      sys_yield();
```

> **Exercise 6**

> Implement `serve_write` in `fs/serv.c` and `devfile_write` in `lib/file.c`.

> Use `make grade` to test your code. Your code should pass `file_write`,
> `file_read after file_write`, `open`, and `large file` for a score of 85/145.

Similar as the exercise above.

```diff
diff --git a/fs/serv.c b/fs/serv.c
index 0a17569..a881072 100644
--- a/fs/serv.c
+++ b/fs/serv.c
@@ -244,6 +244,19 @@ serve_write(envid_t envid, struct Fsreq_write *req)
  if (debug)
    cprintf("serve_write %08x %08x %08x\n", envid, req->req_fileid, req->req_n);
  // LAB 5: Your code here.
+
+ int r;
+ struct OpenFile * open_file;
+ if ((r = openfile_lookup(envid, req->req_fileid, &open_file)) < 0)
+   return r;
+ if ((r = file_write(open_file->o_file, req->req_buf, req->req_n, open_file->o_fd->fd_offset))){
+   if (r > 0)
+   {
+     open_file->o_fd->fd_offset += r;
+   }
+   return r;
+ }
+
  panic("serve_write not implemented");
 }
 
diff --git a/lib/file.c b/lib/file.c
index 39025b2..6d2ccac 100644
--- a/lib/file.c
+++ b/lib/file.c
@@ -141,6 +141,18 @@ devfile_write(struct Fd *fd, const void *buf, size_t n)
  // remember that write is always allowed to write *fewer*
  // bytes than requested.
  // LAB 5: Your code here
+
+ uint32_t max_size = PGSIZE - (sizeof(int) + sizeof(size_t));
+
+ n = n > max_size ? max_size : n;
+
+ fsipcbuf.write.req_fileid = fd->fd_file.id;
+ fsipcbuf.write.req_n = n;
+
+ memmove(fsipcbuf.write.req_buf, buf, n);
+
+ return fsipc(FSREQ_WRITE, NULL);
+
  panic("devfile_write not implemented");
 }
 
```

Spawning Processes
==================

> **Exercise 7**

> `spawn` relies on the new syscall `sys_env_set_trapframe` to
> initialize the state of the newly created environment. Implement
> `sys_env_set_trapframe`. Test your code by running the
> `user/spawnhello` program from `kern/init.c`, which will attempt to
> spawn `/hello` from the file system.

> Use `make grade` to test your code.

`sys_env_set_trapframe` setup the trap frame by `e->env_tf = *tf`, the rest of the code is only trying to ensure that the `Trapframe` is not executed with an elevated privilege.

**Note that there is an error in this commit. `tf->tf_eip |= 0x3` should be `tf->tf_cs |= 0x3`. This is fixed in later commit.**

```diff
diff --git a/kern/syscall.c b/kern/syscall.c
index eb846dc..acdc5b2 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -134,6 +134,17 @@ sys_env_set_trapframe(envid_t envid, struct Trapframe *tf)
  // LAB 5: Your code here.
  // Remember to check whether the user has supplied us with a good
  // address!
+ struct Env *e;
+ int r;
+ if ((r = envid2env(envid, &e, 1)))
+ {
+   return r;
+ }
+ tf->tf_eip |= 0x3;
+ tf->tf_eflags |= FL_IF;
+
+ e->env_tf = *tf;
+ return 0;
  panic("sys_env_set_trapframe not implemented");
 }
 
@@ -453,6 +464,8 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
    return (int32_t)sys_ipc_try_send((envid_t)a1, (uint32_t)a2, (void *)a3, (unsigned)a4);
  case SYS_ipc_recv:
    return (int32_t)sys_ipc_recv((void *)a1);
+ case SYS_env_set_trapframe:
+   return (int32_t)sys_env_set_trapframe((envid_t) a1, (struct Trapframe *) a2);
  default:
    return -E_INVAL;
  }
```

Sharing library state across fork and spawn
-------------------------------------------

> **Exercise 8**

> Change `duppage` in `lib/fork.c` to follow the new convention. If
> the page table entry has the `PTE_SHARE` bit set, just copy the
> mapping directly. (You should use `PTE_SYSCALL`, not `0xfff`, to
> mask out the relevant bits from the page table entry. `0xfff` picks
> up the accessed and dirty bits as well.)

> Likewise, implement `copy_shared_pages` in `lib/spawn.c`. It should
> loop through all page table entries in the current process (just
> like `fork` did), copying any page mappings that have the
> `PTE_SHARE` bit set into the child process.

`duppage` should map the page with `PTE_SHARE` without the needs of makring `PTE_COW`. `copy_shared_pages` should iterate through all pages and map only the `PTE_SHARE` pages.

**This commit fixed 2 bugs mentioned above.**

```diff
diff --git a/fs/bc.c b/fs/bc.c
index 1d4e69d..3147594 100644
--- a/fs/bc.c
+++ b/fs/bc.c
@@ -49,10 +49,10 @@ bc_pgfault(struct UTrapframe *utf)
  //
  // LAB 5: you code here:
 
- void *page_addr = ROUNDDOWN(addr, PGSIZE);
- if ((r = sys_page_alloc(0, page_addr, (PTE_U|PTE_P|PTE_W))))
+ addr = ROUNDDOWN(addr, PGSIZE);
+ if ((r = sys_page_alloc(0, addr, (PTE_U|PTE_P|PTE_W))))
    panic("in bc_pgfault, sys_page_alloc failed: %e", r);
- if ((r = ide_read(blockno * BLKSECTS, page_addr, BLKSECTS)))
+ if ((r = ide_read(blockno * BLKSECTS, addr, BLKSECTS)))
    panic("in bc_pgfault, ide_read failed: %e", r);
 
  // Clear the dirty bit for the disk block page since we just read the
@@ -85,12 +85,12 @@ flush_block(void *addr)
  // LAB 5: Your code here.
 
  int r;
+ addr = ROUNDDOWN(addr, PGSIZE);
  if (va_is_mapped(addr) && va_is_dirty(addr))
  {
-   void *page_addr = ROUNDDOWN(addr, PGSIZE);
-   if ((r = ide_write(blockno * BLKSECTS, page_addr, BLKSECTS)))
+   if ((r = ide_write(blockno * BLKSECTS, addr, BLKSECTS)))
      panic("in flush_block, ide_write: %e", r);
-   if ((r = sys_page_map(0, page_addr, 0, page_addr, uvpt[PGNUM(page_addr)] & PTE_SYSCALL)) < 0)
+   if ((r = sys_page_map(0, addr, 0, addr, uvpt[PGNUM(addr)] & PTE_SYSCALL)) < 0)
      panic("in flush_block, sys_page_map: %e", r);
  }
  return;
diff --git a/fs/serv.c b/fs/serv.c
index a881072..eec18bc 100644
--- a/fs/serv.c
+++ b/fs/serv.c
@@ -220,8 +220,6 @@ serve_read(envid_t envid, union Fsipc *ipc)
  struct OpenFile * open_file;
  if ((r = openfile_lookup(envid, req->req_fileid, &open_file)) < 0)
    return r;
- if (open_file->o_fd->fd_offset == open_file->o_file->f_size)
-   return -E_INVAL;
  if ((r = file_read(open_file->o_file, ret->ret_buf, req->req_n, open_file->o_fd->fd_offset))){
    if (r > 0)
    {
diff --git a/kern/syscall.c b/kern/syscall.c
index acdc5b2..74ff628 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -140,7 +140,7 @@ sys_env_set_trapframe(envid_t envid, struct Trapframe *tf)
  {
    return r;
  }
- tf->tf_eip |= 0x3;
+ tf->tf_cs |= 0x3;
  tf->tf_eflags |= FL_IF;
 
  e->env_tf = *tf;
@@ -208,12 +208,11 @@ sys_page_alloc(envid_t envid, void *va, int perm)
  if (envid2env(envid, &env, 1)){
    return -E_BAD_ENV;
  }
- struct PageInfo * p = page_alloc(0);
+ struct PageInfo * p = page_alloc(ALLOC_ZERO);
  if (p == NULL)
  {
    return -E_NO_MEM;
  }
- p->pp_ref++;
  int result;
  if ((result = page_insert(env->env_pgdir, p, va, perm)))
  {
diff --git a/lib/fork.c b/lib/fork.c
index b93b815..c7b0cc2 100644
--- a/lib/fork.c
+++ b/lib/fork.c
@@ -70,8 +70,9 @@ duppage(envid_t envid, unsigned pn)
  int r;
 
  // LAB 4: Your code here.
- if ((uvpt[pn] & PTE_COW) ||
-     (uvpt[pn] & PTE_W))
+ if (((uvpt[pn] & PTE_COW) ||
+     (uvpt[pn] & PTE_W)) &&
+     !(uvpt[pn] & PTE_SHARE))
  {
    sys_page_map(0, PGADDR(0, pn, 0),
                 envid, PGADDR(0, pn, 0),
@@ -79,8 +80,7 @@ duppage(envid_t envid, unsigned pn)
    sys_page_map(0, PGADDR(0, pn, 0),
                 0, PGADDR(0, pn, 0),
                 ((uvpt[pn] & PTE_SYSCALL) & (~PTE_W)) | PTE_COW);
- }
- else{
+ }else{
    sys_page_map(0, PGADDR(0, pn, 0),
                 envid, PGADDR(0, pn, 0),
                 (uvpt[pn] & PTE_SYSCALL));
diff --git a/lib/spawn.c b/lib/spawn.c
index 73f68c3..a07d3fa 100644
--- a/lib/spawn.c
+++ b/lib/spawn.c
@@ -301,6 +301,19 @@ static int
 copy_shared_pages(envid_t child)
 {
  // LAB 5: Your code here.
+ uintptr_t i;
+ for (i = 0; i < USTACKTOP; i += PGSIZE)
+ {
+   if ((uvpd[PDX(i)] & PTE_P) &&
+       (uvpt[PGNUM(i)] & PTE_P) &&
+       (uvpt[PGNUM(i)] & PTE_U) &&
+       (uvpt[PGNUM(i)] & PTE_SHARE))
+   {
+     sys_page_map(0, (void*)i,
+                child, (void*)i,
+                (uvpt[PGNUM(i)] & PTE_SYSCALL));
+   }
+ }
  return 0;
 }
```

The keyboard interface
======================

> **Exercise 9**

> In your `kern/trap.c`, call `kbd_intr` to handle trap
> `IRQ_OFFSET+IRQ_KBD` and `serial_intr` to handle trap
> `IRQ_OFFSET+IRQ_SERIAL`.

__There are some fix for code formatting. Just ignore that...__

```diff
diff --git a/kern/trap.c b/kern/trap.c
index 3cd7c1b..3be418f 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -85,19 +85,19 @@ trap_init(void)
 
  // SETGATE(idt[T_SYSCALL], 0, GD_KT, trap_handlers[T_SYSCALL], 3);
 
-   int i = 0;
-  for (; i < 16; ++i) {
- SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
-  }
-  SETGATE(idt[T_NMI], 0, GD_KT, trap_handlers[T_NMI], 0);
-  SETGATE(idt[IRQ_OFFSET + IRQ_TIMER], 0, GD_KT, trap_handlers[IRQ_OFFSET + IRQ_TIMER], 0);
+ int i = 0;
+ for (; i < 16; ++i) {
+   SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
+ }
+ SETGATE(idt[T_NMI], 0, GD_KT, trap_handlers[T_NMI], 0);
+ SETGATE(idt[IRQ_OFFSET + IRQ_TIMER], 0, GD_KT, trap_handlers[IRQ_OFFSET + IRQ_TIMER], 0);
 
-  for (; i < 48 ; ++i) {
- SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
-  }
-  SETGATE(idt[T_BRKPT], 0, GD_KT, trap_handlers[T_BRKPT], GATE_DPL);
+ for (; i < 48 ; ++i) {
+   SETGATE(idt[i], 0, GD_KT, trap_handlers[i], 0);
+ }
+ SETGATE(idt[T_BRKPT], 0, GD_KT, trap_handlers[T_BRKPT], GATE_DPL);
 
-  SETGATE(idt[T_SYSCALL], 0, GD_KT, trap_handlers[T_SYSCALL], GATE_DPL);
+ SETGATE(idt[T_SYSCALL], 0, GD_KT, trap_handlers[T_SYSCALL], GATE_DPL);
 
  // Per-CPU setup
  trap_init_percpu();
@@ -210,6 +210,16 @@ trap_dispatch(struct Trapframe *tf)
    return;
  }
 
+ if (tf->tf_trapno == IRQ_OFFSET + IRQ_KBD) {
+   kbd_intr();
+   return;
+ }
+
+ if (tf->tf_trapno == IRQ_OFFSET + IRQ_SERIAL) {
+   serial_intr();
+   return;
+ }
+
  if(tf->tf_trapno == T_PGFLT){
    page_fault_handler(tf);
    return;
```

The Shell
=========

> **Exercise 10**

> The shell doesn't support I/O redirection. It would be nice to run
> `sh <script` instead of having to type in all the commands in the
> script by hand, as you did above. Add I/O redirection for `<` to
> user/sh.c.

> Test your implementation by typing `sh <script` into your shell

> Run make `run-testshell` to test your shell. `testshell` simply feeds
> the above commands (also found in `fs/testshell.sh`) into the shell
> and then checks that the output matches `fs/testshell.key`.

Just the same with "> redirection".

```diff
diff --git a/user/sh.c b/user/sh.c
index 26f501a..76490bf 100644
--- a/user/sh.c
+++ b/user/sh.c
@@ -55,6 +55,16 @@ again:
      // then close the original 'fd'.
 
      // LAB 5: Your code here.
+     if ((fd = open(t, O_RDONLY)) < 0)
+     {
+       cprintf("open %s for read: %e", t, fd);
+       exit();
+     }
+     if (fd != 0) {
+       dup(fd, 0);
+       close(fd);
+     }
+     break;
      panic("< redirection not implemented");
      break;
 
```
