## Summary

I have finished all the exercises/questions. In addition, I have achieved 1
challenge.

Part A: Initialization and transmitting packets
=========================

> **Exercise 1**

> Exercise 1. Add a call to `time_tick` for every clock interrupt in
> `kern/trap.c`. Implement `sys_time_msec` and add it to `syscall` in
> `kern/syscall.c` so that user space has access to the time.

```diff
diff --git a/kern/syscall.c b/kern/syscall.c
index 6725d8c..f1523a9 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -432,6 +432,7 @@ static int
 sys_time_msec(void)
 {
  // LAB 6: Your code here.
+ return time_msec();
  panic("sys_time_msec not implemented");
 }
 
@@ -474,6 +475,8 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
    return (int32_t)sys_ipc_recv((void *)a1);
  case SYS_env_set_trapframe:
    return (int32_t)sys_env_set_trapframe((envid_t) a1, (struct Trapframe *) a2);
+ case SYS_time_msec:
+   return (int32_t)sys_time_msec();
  default:
    return -E_INVAL;
  }
diff --git a/kern/trap.c b/kern/trap.c
index 1fcc101..997c05d 100644
--- a/kern/trap.c
+++ b/kern/trap.c
@@ -243,9 +243,19 @@ trap_dispatch(struct Trapframe *tf)
 
  if (tf->tf_trapno == IRQ_OFFSET + IRQ_TIMER)
  {
-    lapic_eoi();
-    sched_yield();
-    return;
+ // Add time tick increment to clock interrupts.
+ // Be careful! In multiprocessors, clock interrupts are
+ // triggered on every CPU.
+ // LAB 6: Your code here.
+   lapic_eoi();
+
+   if (cpunum() == 0)
+   {
+     time_tick();
+   }
+
+   sched_yield();
+   return;
  }
 
  // Handle keyboard and serial interrupts.
@@ -256,11 +266,6 @@ trap_dispatch(struct Trapframe *tf)
    return;
  }
 
- // Add time tick increment to clock interrupts.
- // Be careful! In multiprocessors, clock interrupts are
- // triggered on every CPU.
- // LAB 6: Your code here.
-
  // Unexpected trap: The user process or the kernel has a bug.
  print_trapframe(tf);
  if (tf->tf_cs == GD_KT)
```

The Network Interface Card
-----------

> **Exercise 2**

> Browse [Intel's Software Developer's Manual](http://pdos.csail.mit.edu/6.828/2011/readings/hardware/8254x_GBe_SDM.pdf) for the E1000.
> This manual covers several closely related Ethernet controllers. QEMU
> emulates the 82540EM.

> You should skim over chapter 2 now to get a feel for the device. To write
> your driver, you'll need to be familiar with chapters 3 and 14, as well as
> 4.1 (though not 4.1's subsections). You'll also need to use chapter 13 as
> reference. The other chapters mostly cover components of the E1000 that your
> driver won't have to interact with. Don't worry about the details right now;
> just get a feel for how the document is structured so you can find things
> later.

> While reading the manual, keep in mind that the E1000 is a sophisticated
> device with many advanced features. A working E1000 driver only needs a
> fraction of the features and interfaces that the NIC provides. Think
> carefully about the easiest way to interface with the card. We strongly
> recommend that you get a basic driver working before taking advantage of
> the advanced features.

Done.

PCI Interface
-----------

> **Exercise 3**

> Implement an attach function to initialize the E1000. Add an entry
> to the `pci_attach_vendor` array in `kern/pci.c` to trigger your
> function if a matching PCI device is found (be sure to put it before
> the `{0, 0, 0}` entry that mark the end of the table). You can find
> the vendor ID and device ID of the 82540EM that QEMU emulates in
> section 5.2. You should also see these listed when JOS scans the PCI
> bus while booting.

> For now, just enable the E1000 device via `pci_func_enable`. We'll
> add more initialization throughout the lab.

> We have provided the `kern/e1000.c` and `kern/e1000.h` files for you
> so that you do not need to mess with the build system. You may still
> need to include the `e1000.h` file in other places in the kernel.

> When you boot your kernel, you should see it print that the PCI
> function of the E1000 card was enabled. Your code should now pass
> the pci attach test of `make grade`.

```diff
diff --git a/kern/e1000.c b/kern/e1000.c
index 7570e75..0909fc4 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -1,3 +1,10 @@
 #include <kern/e1000.h>
 
 // LAB 6: Your driver code here
+
+int
+e1000_attach(struct pci_func *pcif){
+ // enable PCI function
+ pci_func_enable(pcif);
+ return 0;
+}
diff --git a/kern/e1000.h b/kern/e1000.h
index e563ac4..28f6252 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -1,4 +1,8 @@
 #ifndef JOS_KERN_E1000_H
 #define JOS_KERN_E1000_H
 
+#include <kern/pci.h>
+
+int e1000_attach(struct pci_func *pcif);
+
 #endif // JOS_KERN_E1000_H
diff --git a/kern/pci.c b/kern/pci.c
index 1b00be5..3b15706 100644
--- a/kern/pci.c
+++ b/kern/pci.c
@@ -31,6 +31,7 @@ struct pci_driver pci_attach_class[] = {
 // pci_attach_vendor matches the vendor ID and device ID of a PCI device. key1
 // and key2 should be the vendor ID and device ID respectively
 struct pci_driver pci_attach_vendor[] = {
+ { 0x8086, 0x100e, e1000_attach},
  { 0, 0, 0 },
 };
 
```

Memory-mapped I/O
-----------

> **Exercise 4**

> In your attach function, create a virtual memory mapping for the
> E1000's BAR 0. Since this is device memory and not regular DRAM,
> you'll have to tell the CPU that it isn't safe to cache access to
> this memory. Luckily, the page tables provide bits for this purpose;
> simply create the mapping with `PTE_PCD|PTE_PWT` (cache-disable and
> write-through). (If you're interested in more details on this, see
> section 10.5 of IA32 volume 3A.)

> You'll want to record where you made this mapping in a variable so
> you can later access the registers you just mapped. Take a look at
> the `lapic` variable in `kern/lapic.c` for an example of one way to
> do this. If you do use a pointer to the device register mapping, be
> sure to declare it `volatile`; otherwise, the compiler is allowed to
> cache values and reorder accesses to this memory.

> To test your mapping, try printing out the device status register
> (section 13.4.2). This is a 4 byte register that starts at byte 8
> of the register space. You should get `0x80080783`, which indicates
> a full duplex link is up at 1000 MB/s, among other things.

```diff
diff --git a/kern/e1000.c b/kern/e1000.c
index 0909fc4..9b931d2 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -6,5 +6,8 @@ int
 e1000_attach(struct pci_func *pcif){
  // enable PCI function
  pci_func_enable(pcif);
+ // create virtual memory mapping
+ e1000 = mmio_map_region(pcif->reg_base[0], pcif->reg_size[0]);
+ assert(e1000[E1000_STATUS] == 0x80080783);
  return 0;
 }
diff --git a/kern/e1000.h b/kern/e1000.h
index 28f6252..d631615 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -2,6 +2,27 @@
 #define JOS_KERN_E1000_H
 
 #include <kern/pci.h>
+#include <kern/pmap.h>
+
+// Some macro adapted from qemu e1000_hw.h
+
+/* PCI Device IDs */
+#define E1000_DEV_ID_82540EM             0x100E
+/* Register Set. (82543, 82544)
+ *
+ * Registers are defined to be 32 bits and  should be accessed as 32 bit values.
+ * These registers are physically located on the NIC, but are mapped into the
+ * host memory address space.
+ *
+ * RW - register is both readable and writable
+ * RO - register is read only
+ * WO - register is write only
+ * R/clr - register is read only and is cleared when read
+ * A - register array
+ */
+#define E1000_STATUS   0x00008/4  /* Device Status - RO */
+
+volatile uint32_t * e1000;
 
 int e1000_attach(struct pci_func *pcif);
 
```

Transmitting Packets
-----------

C Structures
-----------

> **Exercise 5**

> Perform the initialization steps described in section 14.5
> (but not its subsections). Use section 13 as a reference for the registers
> the initialization process refers to and sections 3.3.3 and 3.4 for
> reference to the transmit descriptors and transmit descriptor array.

> Be mindful of the alignment requirements on the transmit descriptor array
> and the restrictions on length of this array. Since `TDLEN` must be 128-byte
> aligned and each transmit descriptor is 16 bytes, your transmit descriptor
> array will need some multiple of 8 transmit descriptors. However, don't use
> more than 64 descriptors or our tests won't be able to test transmit ring
> overflow.

> For the `TCTL.COLD`, you can assume full-duplex operation. For TIPG, refer
> to the default values described in table 13-77 of section 13.4.34 for the
> IEEE 802.3 standard IPG (don't use the values in the table in section 14.5).

```diff
diff --git a/kern/e1000.c b/kern/e1000.c
index 9b931d2..81b47bb 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -2,12 +2,47 @@
 
 // LAB 6: Your driver code here
 
+struct e1000_tx_desc tx_desc_buf[TXRING_LEN] __attribute__ ((aligned (PGSIZE)));
+struct e1000_data tx_data_buf[TXRING_LEN] __attribute__ ((aligned (PGSIZE)));
+
+static void
+init_desc(){
+ int i;
+ for (i = 0; i < TXRING_LEN; ++i)
+ {
+   tx_desc_buf[i].buffer_addr = PADDR(&tx_data_buf[i]);
+   tx_desc_buf[i].upper.fields.status = E1000_TXD_STAT_DD;
+ }
+}
+
+static void
+e1000_init(){
+ assert(e1000[E1000_STATUS] == 0x80080783);
+ e1000[E1000_TDBAL] = PADDR(tx_desc_buf);
+ e1000[E1000_TDBAH] = 0x0;
+ e1000[E1000_TDH] = 0x0;
+ e1000[E1000_TDT] = 0x0;
+ e1000[E1000_TDLEN] = TXRING_LEN * sizeof(struct e1000_tx_desc);
+ e1000[E1000_TCTL] = VALUEATMASK(1, E1000_TCTL_EN) |
+           VALUEATMASK(1, E1000_TCTL_PSP) |
+           VALUEATMASK(0x10, E1000_TCTL_CT) |
+           VALUEATMASK(0x40, E1000_TCTL_COLD);
+ e1000[E1000_TIPG] = VALUEATMASK(10, E1000_TIPG_IPGT) |
+           VALUEATMASK(8, E1000_TIPG_IPGR1) |
+           VALUEATMASK(6, E1000_TIPG_IPGR2);
+}
+
 int
 e1000_attach(struct pci_func *pcif){
  // enable PCI function
  pci_func_enable(pcif);
+ // init descriptor
+ init_desc();
  // create virtual memory mapping
  e1000 = mmio_map_region(pcif->reg_base[0], pcif->reg_size[0]);
+ // check the status register
  assert(e1000[E1000_STATUS] == 0x80080783);
+ // init the hardware
+ e1000_init();
  return 0;
 }
diff --git a/kern/e1000.h b/kern/e1000.h
index d631615..802609c 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -4,7 +4,7 @@
 #include <kern/pci.h>
 #include <kern/pmap.h>
 
-// Some macro adapted from qemu e1000_hw.h
+// Some macro adapted from linux e1000_hw.h
 
 /* PCI Device IDs */
 #define E1000_DEV_ID_82540EM             0x100E
@@ -20,8 +20,81 @@
  * R/clr - register is read only and is cleared when read
  * A - register array
  */
-#define E1000_STATUS   0x00008/4  /* Device Status - RO */
+#define E1000_STATUS   0x00008 / 4  /* Device Status - RO */
+#define E1000_TCTL     0x00400 / 4  /* TX Control - RW */
+#define E1000_TIPG     0x00410 / 4  /* TX Inter-packet gap -RW */
+#define E1000_TDBAL    0x03800 / 4  /* TX Descriptor Base Address Low - RW */
+#define E1000_TDBAH    0x03804 / 4  /* TX Descriptor Base Address High - RW */
+#define E1000_TDLEN    0x03808 / 4  /* TX Descriptor Length - RW */
+#define E1000_TDH      0x03810 / 4  /* TX Descriptor Head - RW */
+#define E1000_TDT      0x03818 / 4 /* TX Descripotr Tail - RW */
+/* Transmit Control */
+#define E1000_TCTL_RST    0x00000001    /* software reset */
+#define E1000_TCTL_EN     0x00000002    /* enable tx */
+#define E1000_TCTL_BCE    0x00000004    /* busy check enable */
+#define E1000_TCTL_PSP    0x00000008    /* pad short packets */
+#define E1000_TCTL_CT     0x00000ff0    /* collision threshold */
+#define E1000_TCTL_COLD   0x003ff000    /* collision distance */
+#define E1000_TCTL_SWXOFF 0x00400000    /* SW Xoff transmission */
+#define E1000_TCTL_PBE    0x00800000    /* Packet Burst Enable */
+#define E1000_TCTL_RTLC   0x01000000    /* Re-transmit on late collision */
+#define E1000_TCTL_NRTU   0x02000000    /* No Re-transmit on underrun */
+#define E1000_TCTL_MULR   0x10000000    /* Multiple request support */
+ /* Transmit Descriptor bit definitions */
+#define E1000_TXD_DTYP_D     0x00100000 /* Data Descriptor */
+#define E1000_TXD_DTYP_C     0x00000000 /* Context Descriptor */
+#define E1000_TXD_POPTS_IXSM 0x01       /* Insert IP checksum */
+#define E1000_TXD_POPTS_TXSM 0x02       /* Insert TCP/UDP checksum */
+#define E1000_TXD_CMD_EOP    0x01000000 /* End of Packet */
+#define E1000_TXD_CMD_IFCS   0x02000000 /* Insert FCS (Ethernet CRC) */
+#define E1000_TXD_CMD_IC     0x04000000 /* Insert Checksum */
+#define E1000_TXD_CMD_RS     0x08000000 /* Report Status */
+#define E1000_TXD_CMD_RPS    0x10000000 /* Report Packet Sent */
+#define E1000_TXD_CMD_DEXT   0x20000000 /* Descriptor extension (0 = legacy) */
+#define E1000_TXD_CMD_VLE    0x40000000 /* Add VLAN tag */
+#define E1000_TXD_CMD_IDE    0x80000000 /* Enable Tidv register */
+#define E1000_TXD_STAT_DD    0x00000001 /* Descriptor Done */
+#define E1000_TXD_STAT_EC    0x00000002 /* Excess Collisions */
+#define E1000_TXD_STAT_LC    0x00000004 /* Late Collisions */
+#define E1000_TXD_STAT_TU    0x00000008 /* Transmit underrun */
+#define E1000_TXD_CMD_TCP    0x01000000 /* TCP packet */
+#define E1000_TXD_CMD_IP     0x02000000 /* IP packet */
+#define E1000_TXD_CMD_TSE    0x04000000 /* TCP Seg enable */
+#define E1000_TXD_STAT_TC    0x00000004 /* Tx Underrun */
+ /* TX Inter-packet gap bit definitions */
+#define E1000_TIPG_IPGT      0x000003FF
+#define E1000_TIPG_IPGR1     0x000FFA00
+#define E1000_TIPG_IPGR2     0x3FF00000
 
+#define TXRING_LEN 64
+#define TXDATA_SIZE 2048
+/* Transmit Descriptor */
+struct e1000_tx_desc {
+    uint64_t buffer_addr;       /* Address of the descriptor's data buffer */
+    union {
+        uint32_t data;
+        struct {
+            uint16_t length;    /* Data buffer length */
+            uint8_t cso;        /* Checksum offset */
+            uint8_t cmd;        /* Descriptor control */
+        } flags;
+    } lower;
+    union {
+        uint32_t data;
+        struct {
+            uint8_t status;     /* Descriptor status */
+            uint8_t css;        /* Checksum start */
+            uint16_t special;
+        } fields;
+    } upper;
+};
+
+/* Data */
+struct e1000_data {
+    uint8_t data[4096];
+};
+
+#define VALUEATMASK(value, mask) value * ((mask) & ~((mask) << 1))
 volatile uint32_t * e1000;
 
 int e1000_attach(struct pci_func *pcif);
```

> **Exercise 6**

> Write a function to transmit a packet by checking that the next descriptor
> is free, copying the packet data into the next descriptor, and updating
> `TDT`. Make sure you handle the transmit queue being full.

```diff
diff --git a/kern/e1000.c b/kern/e1000.c
index 81b47bb..3dd4c4f 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -46,3 +46,21 @@ e1000_attach(struct pci_func *pcif){
  e1000_init();
  return 0;
 }
+
+int
+e1000_xmit(void * addr, size_t length){
+ uint32_t tail = e1000[E1000_TDT];
+ struct e1000_tx_desc * tail_desc = &tx_desc_buf[tail];
+ if (tail_desc->upper.fields.status != E1000_TXD_STAT_DD)
+ {
+   return -1;
+ }
+ length = length > DATA_SIZE ? DATA_SIZE : length;
+ memmove(&tx_data_buf[tail], addr, length);
+ tail_desc->lower.flags.length = length;
+ tail_desc->upper.fields.status = 0;
+ tail_desc->lower.data |=  (E1000_TXD_CMD_RS |
+                E1000_TXD_CMD_EOP);
+ e1000[E1000_TDT] = (tail + 1) % TXRING_LEN;
+ return 0;
+}
diff --git a/kern/e1000.h b/kern/e1000.h
index 802609c..7fba751 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -3,6 +3,7 @@
 
 #include <kern/pci.h>
 #include <kern/pmap.h>
+#include <inc/string.h>
 
 // Some macro adapted from linux e1000_hw.h
 
@@ -67,7 +68,7 @@
 #define E1000_TIPG_IPGR2     0x3FF00000
 
 #define TXRING_LEN 64
-#define TXDATA_SIZE 2048
+#define DATA_SIZE 4096
 /* Transmit Descriptor */
 struct e1000_tx_desc {
     uint64_t buffer_addr;       /* Address of the descriptor's data buffer */
@@ -91,12 +92,13 @@ struct e1000_tx_desc {
 
 /* Data */
 struct e1000_data {
-    uint8_t data[4096];
+    uint8_t data[DATA_SIZE];
 };
 
 #define VALUEATMASK(value, mask) value * ((mask) & ~((mask) << 1))
 volatile uint32_t * e1000;
 
 int e1000_attach(struct pci_func *pcif);
+int e1000_xmit(void * addr, size_t length);
 
 #endif // JOS_KERN_E1000_H
```

> **Exercise 7**

> Add a system call that lets you transmit packets from user space. The exact
> interface is up to you. Don't forget to check any pointers passed to the
> kernel from user space.

```diff
diff --git a/inc/lib.h b/inc/lib.h
index 181a790..99965c8 100644
--- a/inc/lib.h
+++ b/inc/lib.h
@@ -60,6 +60,7 @@ int sys_page_unmap(envid_t env, void *pg);
 int  sys_ipc_try_send(envid_t to_env, uint32_t value, void *pg, int perm);
 int  sys_ipc_recv(void *rcv_pg);
 unsigned int sys_time_msec(void);
+int sys_net_xmit(void * addr, size_t length);
 
 // This must be inlined.  Exercise for reader: why?
 static __inline envid_t __attribute__((always_inline))
diff --git a/inc/syscall.h b/inc/syscall.h
index 36f26de..81d00e0 100644
--- a/inc/syscall.h
+++ b/inc/syscall.h
@@ -18,6 +18,7 @@ enum {
  SYS_ipc_try_send,
  SYS_ipc_recv,
  SYS_time_msec,
+ SYS_net_xmit,
  NSYSCALLS
 };
 
diff --git a/kern/e1000.c b/kern/e1000.c
index 3dd4c4f..36ca0be 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -48,7 +48,7 @@ e1000_attach(struct pci_func *pcif){
 }
 
 int
-e1000_xmit(void * addr, size_t length){
+e1000_xmit(uint8_t * addr, size_t length){
  uint32_t tail = e1000[E1000_TDT];
  struct e1000_tx_desc * tail_desc = &tx_desc_buf[tail];
  if (tail_desc->upper.fields.status != E1000_TXD_STAT_DD)
diff --git a/kern/e1000.h b/kern/e1000.h
index 7fba751..f7e5b77 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -99,6 +99,6 @@ struct e1000_data {
 volatile uint32_t * e1000;
 
 int e1000_attach(struct pci_func *pcif);
-int e1000_xmit(void * addr, size_t length);
+int e1000_xmit(uint8_t * addr, size_t length);
 
 #endif // JOS_KERN_E1000_H
diff --git a/kern/syscall.c b/kern/syscall.c
index f1523a9..1f64978 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -12,6 +12,7 @@
 #include <kern/console.h>
 #include <kern/sched.h>
 #include <kern/time.h>
+#include <kern/e1000.h>
 
 // Print a string to the system console.
 // The string is exactly 'len' characters long.
@@ -436,6 +437,14 @@ sys_time_msec(void)
  panic("sys_time_msec not implemented");
 }
 
+// Transmit a network packet
+static int
+sys_net_xmit(uint8_t * addr, size_t length)
+{
+ user_mem_assert(curenv, addr, length, PTE_U);
+ return e1000_xmit(addr, length);
+}
+
 // Dispatches to the correct kernel function, passing the arguments.
 int32_t
 syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4, uint32_t a5)
@@ -477,6 +486,8 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
    return (int32_t)sys_env_set_trapframe((envid_t) a1, (struct Trapframe *) a2);
  case SYS_time_msec:
    return (int32_t)sys_time_msec();
+ case SYS_net_xmit:
+   return (int32_t)sys_net_xmit((uint8_t *)a1, (size_t)a2);
  default:
    return -E_INVAL;
  }
diff --git a/lib/syscall.c b/lib/syscall.c
index 8a199ce..9175406 100644
--- a/lib/syscall.c
+++ b/lib/syscall.c
@@ -122,3 +122,9 @@ sys_time_msec(void)
 {
  return (unsigned int) syscall(SYS_time_msec, 0, 0, 0, 0, 0, 0);
 }
+
+int
+sys_net_xmit(void * addr, size_t length)
+{
+ return (int) syscall(SYS_net_xmit, 0, (uint32_t)addr, (uint32_t)length, 0, 0, 0);
+}
```

Transmitting Packets: Network Server
-----------

> **Exercise 8**

> Implement `net/output.c`.

```diff
diff --git a/net/output.c b/net/output.c
index f577c4e..4f3b21d 100644
--- a/net/output.c
+++ b/net/output.c
@@ -10,4 +10,14 @@ output(envid_t ns_envid)
  // LAB 6: Your code here:
  //  - read a packet from the network server
  //  - send the packet to the device driver
+ uint32_t req;
+
+ while (1) {
+   req = ipc_recv(0, &nsipcbuf, 0);
+   if (req == NSREQ_OUTPUT) {
+     while(sys_net_xmit(nsipcbuf.pkt.jp_data, nsipcbuf.pkt.jp_len) < 0) {
+       sys_yield();
+     }
+   }
+ }
 }
```

> **Question**

> 1.  How did you structure your transmit implementation? In particular, what
>     do you do if the transmit ring is full?

The driver function only tries to sent the packet. If the hardware cannot send the packet sucessfully, an error code will be passed to user level porgram to handle the problem. It is the same when transmit ring is full. User level program has to deal with retransmission.

Part B: Receiving packets and the web server
=========================

Receiving Packets
-----------

> **Exercise 9**

> Read section 3.2. You can ignore anything about interrupts and checksum
> offloading (you can return to these sections if you decide to use these
> features later), and you don't have to be concerned with the details of
> thresholds and how the card's internal caches work.

Done.

> **Exercise 10**

> Set up the receive queue and configure the E1000 by following the process in
> section 14.4. You don't have to support "long packets" or multicast. For
> now, don't configure the card to use interrupts; you can change that later
> if you decide to use receive interrupts. Also, configure the E1000 to strip
> the Ethernet CRC, since the grade script expects it to be stripped.

> By default, the card will filter out all packets. You have to configure the
> Receive Address Registers (`RAL` and `RAH`) with the card's own MAC address
> in order to accept packets addressed to that card. You can simply hard-code
> QEMU's default MAC address of `52:54:00:12:34:56` (we already hard-code this
> in `lwIP`, so doing it here too doesn't make things any worse). Be very
> careful with the byte order; MAC addresses are written from lowest-order
> byte to highest-order byte, so `52:54:00:12` are the low-order 32 bits of
> the MAC address and `34:56` are the high-order 16 bits.

> The E1000 only supports a specific set of receive buffer sizes (given in the
> description of `RCTL.BSIZE` in 13.4.22). If you make your receive packet
> buffers large enough and disable long packets, you won't have to worry about
> packets spanning multiple receive buffers. Also, remember that, just like
> for transmit, the receive queue and the packet buffers must be contiguous in
> physical memory.

```diff
diff --git a/kern/e1000.c b/kern/e1000.c
index 36ca0be..bb56336 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -5,6 +5,9 @@
 struct e1000_tx_desc tx_desc_buf[TXRING_LEN] __attribute__ ((aligned (PGSIZE)));
 struct e1000_data tx_data_buf[TXRING_LEN] __attribute__ ((aligned (PGSIZE)));
 
+struct e1000_rx_desc rx_desc_buf[RXRING_LEN] __attribute__ ((aligned (PGSIZE)));
+struct e1000_data rx_data_buf[RXRING_LEN] __attribute__ ((aligned (PGSIZE)));
+
 static void
 init_desc(){
  int i;
@@ -13,6 +16,10 @@ init_desc(){
    tx_desc_buf[i].buffer_addr = PADDR(&tx_data_buf[i]);
    tx_desc_buf[i].upper.fields.status = E1000_TXD_STAT_DD;
  }
+ for (i = 0; i < RXRING_LEN; ++i)
+ {
+   rx_desc_buf[i].buffer_addr = PADDR(&rx_data_buf[i]);
+ }
 }
 
 static void
@@ -30,6 +37,22 @@ e1000_init(){
  e1000[E1000_TIPG] = VALUEATMASK(10, E1000_TIPG_IPGT) |
            VALUEATMASK(8, E1000_TIPG_IPGR1) |
            VALUEATMASK(6, E1000_TIPG_IPGR2);
+ e1000[E1000_RAL] = 0x12005452;
+ e1000[E1000_RAH] = 0x00005634 | E1000_RAH_AV;
+ e1000[E1000_RDBAL] = PADDR(rx_desc_buf);
+ e1000[E1000_RDBAH] = 0x0;
+ e1000[E1000_RDLEN] = RXRING_LEN * sizeof(struct e1000_rx_desc);
+ e1000[E1000_RDH] = 0x0;
+ e1000[E1000_RDT] = RXRING_LEN;
+ e1000[E1000_RCTL] = E1000_RCTL_EN |
+           !E1000_RCTL_LPE |
+           E1000_RCTL_LBM_NO |
+           E1000_RCTL_RDMTS_HALF |
+           E1000_RCTL_MO_0 |
+           E1000_RCTL_BAM |
+           E1000_RCTL_BSEX |
+           E1000_RCTL_SZ_4096 |
+           E1000_RCTL_SECRC;
 }
 
 int
diff --git a/kern/e1000.h b/kern/e1000.h
index f7e5b77..22ce24a 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -28,7 +28,16 @@
 #define E1000_TDBAH    0x03804 / 4  /* TX Descriptor Base Address High - RW */
 #define E1000_TDLEN    0x03808 / 4  /* TX Descriptor Length - RW */
 #define E1000_TDH      0x03810 / 4  /* TX Descriptor Head - RW */
-#define E1000_TDT      0x03818 / 4 /* TX Descripotr Tail - RW */
+#define E1000_TDT      0x03818 / 4  /* TX Descripotr Tail - RW */
+#define E1000_RCTL     0x00100 / 4  /* RX Control - RW */
+#define E1000_RA       0x05400 / 4  /* Receive Address - RW Array */
+#define E1000_RAL      0x05400 / 4  /* Receive Address Low - RW */
+#define E1000_RAH      0x05404 / 4  /* Receive Address HIGH - RW */
+#define E1000_RDBAL    0x02800 / 4  /* RX Descriptor Base Address Low - RW */
+#define E1000_RDBAH    0x02804 / 4  /* RX Descriptor Base Address High - RW */
+#define E1000_RDLEN    0x02808 / 4  /* RX Descriptor Length - RW */
+#define E1000_RDH      0x02810 / 4  /* RX Descriptor Head - RW */
+#define E1000_RDT      0x02818 / 4  /* RX Descriptor Tail - RW */
 /* Transmit Control */
 #define E1000_TCTL_RST    0x00000001    /* software reset */
 #define E1000_TCTL_EN     0x00000002    /* enable tx */
@@ -41,6 +50,47 @@
 #define E1000_TCTL_RTLC   0x01000000    /* Re-transmit on late collision */
 #define E1000_TCTL_NRTU   0x02000000    /* No Re-transmit on underrun */
 #define E1000_TCTL_MULR   0x10000000    /* Multiple request support */
+ /* Receive Control */
+#define E1000_RCTL_RST            0x00000001    /* Software reset */
+#define E1000_RCTL_EN             0x00000002    /* enable */
+#define E1000_RCTL_SBP            0x00000004    /* store bad packet */
+#define E1000_RCTL_UPE            0x00000008    /* unicast promiscuous enable */
+#define E1000_RCTL_MPE            0x00000010    /* multicast promiscuous enab */
+#define E1000_RCTL_LPE            0x00000020    /* long packet enable */
+#define E1000_RCTL_LBM_NO         0x00000000    /* no loopback mode */
+#define E1000_RCTL_LBM_MAC        0x00000040    /* MAC loopback mode */
+#define E1000_RCTL_LBM_SLP        0x00000080    /* serial link loopback mode */
+#define E1000_RCTL_LBM_TCVR       0x000000C0    /* tcvr loopback mode */
+#define E1000_RCTL_DTYP_MASK      0x00000C00    /* Descriptor type mask */
+#define E1000_RCTL_DTYP_PS        0x00000400    /* Packet Split descriptor */
+#define E1000_RCTL_RDMTS_HALF     0x00000000    /* rx desc min threshold size */
+#define E1000_RCTL_RDMTS_QUAT     0x00000100    /* rx desc min threshold size */
+#define E1000_RCTL_RDMTS_EIGTH    0x00000200    /* rx desc min threshold size */
+#define E1000_RCTL_MO_SHIFT       12            /* multicast offset shift */
+#define E1000_RCTL_MO_0           0x00000000    /* multicast offset 11:0 */
+#define E1000_RCTL_MO_1           0x00001000    /* multicast offset 12:1 */
+#define E1000_RCTL_MO_2           0x00002000    /* multicast offset 13:2 */
+#define E1000_RCTL_MO_3           0x00003000    /* multicast offset 15:4 */
+#define E1000_RCTL_MDR            0x00004000    /* multicast desc ring 0 */
+#define E1000_RCTL_BAM            0x00008000    /* broadcast enable */
+/* these buffer sizes are valid if E1000_RCTL_BSEX is 0 */
+#define E1000_RCTL_SZ_2048        0x00000000    /* rx buffer size 2048 */
+#define E1000_RCTL_SZ_1024        0x00010000    /* rx buffer size 1024 */
+#define E1000_RCTL_SZ_512         0x00020000    /* rx buffer size 512 */
+#define E1000_RCTL_SZ_256         0x00030000    /* rx buffer size 256 */
+/* these buffer sizes are valid if E1000_RCTL_BSEX is 1 */
+#define E1000_RCTL_SZ_16384       0x00010000    /* rx buffer size 16384 */
+#define E1000_RCTL_SZ_8192        0x00020000    /* rx buffer size 8192 */
+#define E1000_RCTL_SZ_4096        0x00030000    /* rx buffer size 4096 */
+#define E1000_RCTL_VFE            0x00040000    /* vlan filter enable */
+#define E1000_RCTL_CFIEN          0x00080000    /* canonical form enable */
+#define E1000_RCTL_CFI            0x00100000    /* canonical form indicator */
+#define E1000_RCTL_DPF            0x00400000    /* discard pause frames */
+#define E1000_RCTL_PMCF           0x00800000    /* pass MAC control frames */
+#define E1000_RCTL_BSEX           0x02000000    /* Buffer size extension */
+#define E1000_RCTL_SECRC          0x04000000    /* Strip Ethernet CRC */
+#define E1000_RCTL_FLXBUF_MASK    0x78000000    /* Flexible buffer size */
+#define E1000_RCTL_FLXBUF_SHIFT   27            /* Flexible buffer shift */
  /* Transmit Descriptor bit definitions */
 #define E1000_TXD_DTYP_D     0x00100000 /* Data Descriptor */
 #define E1000_TXD_DTYP_C     0x00000000 /* Context Descriptor */
@@ -67,7 +117,10 @@
 #define E1000_TIPG_IPGR1     0x000FFA00
 #define E1000_TIPG_IPGR2     0x3FF00000
 
+#define E1000_RAH_AV  0x80000000        /* Receive descriptor valid */
+
 #define TXRING_LEN 64
+#define RXRING_LEN 128
 #define DATA_SIZE 4096
 /* Transmit Descriptor */
 struct e1000_tx_desc {
@@ -90,6 +143,16 @@ struct e1000_tx_desc {
     } upper;
 };
 
+/* Receive Descriptor */
+struct e1000_rx_desc {
+    uint64_t buffer_addr; /* Address of the descriptor's data buffer */
+    uint16_t length;     /* Length of data DMAed into data buffer */
+    uint16_t csum;       /* Packet checksum */
+    uint8_t status;      /* Descriptor status */
+    uint8_t errors;      /* Descriptor Errors */
+    uint16_t special;
+};
+
 /* Data */
 struct e1000_data {
     uint8_t data[DATA_SIZE];
```

> **Exercise 11**

> Write a function to receive a packet from the E1000 and expose it to user
> space by adding a system call. Make sure you handle the receive queue being
> empty.

> If you decide to use interrupts to detect when packets are received, you'll
> need to write code to handle these interrupts. If you do use interrupts,
> note that, once an interrupt is asserted, it will remain asserted until the
> driver clears the interrupt. In your interrupt handler make sure to clear
> the interrupt handled as soon as you handle it. If you don't, after
> returning from your interrupt handler, the CPU will jump back into it again.
> In addition to clearing the interrupts on the E1000 card, interrupts also
> need to be cleared on the LAPIC. Use `lapic_eoi` to do so.

```diff
diff --git a/inc/lib.h b/inc/lib.h
index 99965c8..c019a25 100644
--- a/inc/lib.h
+++ b/inc/lib.h
@@ -61,6 +61,7 @@ int sys_ipc_try_send(envid_t to_env, uint32_t value, void *pg, int perm);
 int  sys_ipc_recv(void *rcv_pg);
 unsigned int sys_time_msec(void);
 int sys_net_xmit(void * addr, size_t length);
+int sys_net_recv(void * addr);
 
 // This must be inlined.  Exercise for reader: why?
 static __inline envid_t __attribute__((always_inline))
diff --git a/inc/syscall.h b/inc/syscall.h
index 81d00e0..c48618a 100644
--- a/inc/syscall.h
+++ b/inc/syscall.h
@@ -19,6 +19,7 @@ enum {
  SYS_ipc_recv,
  SYS_time_msec,
  SYS_net_xmit,
+ SYS_net_recv,
  NSYSCALLS
 };
 
diff --git a/kern/e1000.c b/kern/e1000.c
index bb56336..01243dd 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -87,3 +87,20 @@ e1000_xmit(uint8_t * addr, size_t length){
  e1000[E1000_TDT] = (tail + 1) % TXRING_LEN;
  return 0;
 }
+
+int
+e1000_recv(uint8_t * data){
+ static uint32_t real_tail = 0;
+ uint32_t tail = real_tail;
+ struct e1000_rx_desc * tail_desc = &rx_desc_buf[tail];
+ if (!(tail_desc->status & E1000_RXD_STAT_DD))
+ {
+   return -1;
+ }
+ size_t length = tail_desc->length;
+ memmove(data, &rx_data_buf[tail], length);
+ tail_desc->status = 0;
+ e1000[E1000_RDT] = tail;
+ real_tail = (tail + 1) % RXRING_LEN;
+ return length;
+}
\ No newline at end of file
diff --git a/kern/e1000.h b/kern/e1000.h
index 22ce24a..39ca612 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -112,6 +112,30 @@
 #define E1000_TXD_CMD_IP     0x02000000 /* IP packet */
 #define E1000_TXD_CMD_TSE    0x04000000 /* TCP Seg enable */
 #define E1000_TXD_STAT_TC    0x00000004 /* Tx Underrun */
+/* Receive Descriptor bit definitions */
+#define E1000_RXD_STAT_DD       0x01    /* Descriptor Done */
+#define E1000_RXD_STAT_EOP      0x02    /* End of Packet */
+#define E1000_RXD_STAT_IXSM     0x04    /* Ignore checksum */
+#define E1000_RXD_STAT_VP       0x08    /* IEEE VLAN Packet */
+#define E1000_RXD_STAT_UDPCS    0x10    /* UDP xsum caculated */
+#define E1000_RXD_STAT_TCPCS    0x20    /* TCP xsum calculated */
+#define E1000_RXD_STAT_IPCS     0x40    /* IP xsum calculated */
+#define E1000_RXD_STAT_PIF      0x80    /* passed in-exact filter */
+#define E1000_RXD_STAT_IPIDV    0x200   /* IP identification valid */
+#define E1000_RXD_STAT_UDPV     0x400   /* Valid UDP checksum */
+#define E1000_RXD_STAT_ACK      0x8000  /* ACK Packet indication */
+#define E1000_RXD_ERR_CE        0x01    /* CRC Error */
+#define E1000_RXD_ERR_SE        0x02    /* Symbol Error */
+#define E1000_RXD_ERR_SEQ       0x04    /* Sequence Error */
+#define E1000_RXD_ERR_CXE       0x10    /* Carrier Extension Error */
+#define E1000_RXD_ERR_TCPE      0x20    /* TCP/UDP Checksum Error */
+#define E1000_RXD_ERR_IPE       0x40    /* IP Checksum Error */
+#define E1000_RXD_ERR_RXE       0x80    /* Rx Data Error */
+#define E1000_RXD_SPC_VLAN_MASK 0x0FFF  /* VLAN ID is in lower 12 bits */
+#define E1000_RXD_SPC_PRI_MASK  0xE000  /* Priority is in upper 3 bits */
+#define E1000_RXD_SPC_PRI_SHIFT 13
+#define E1000_RXD_SPC_CFI_MASK  0x1000  /* CFI is bit 12 */
+#define E1000_RXD_SPC_CFI_SHIFT 12
  /* TX Inter-packet gap bit definitions */
 #define E1000_TIPG_IPGT      0x000003FF
 #define E1000_TIPG_IPGR1     0x000FFA00
@@ -163,5 +187,6 @@ volatile uint32_t * e1000;
 
 int e1000_attach(struct pci_func *pcif);
 int e1000_xmit(uint8_t * addr, size_t length);
+int e1000_recv(uint8_t * addr);
 
 #endif // JOS_KERN_E1000_H
diff --git a/kern/syscall.c b/kern/syscall.c
index 1f64978..45b85e5 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -445,6 +445,15 @@ sys_net_xmit(uint8_t * addr, size_t length)
  return e1000_xmit(addr, length);
 }
 
+// Receive a network packet
+static int
+sys_net_recv(uint8_t * addr)
+{
+ user_mem_assert(curenv, addr, DATA_SIZE, PTE_U);
+ return e1000_recv(addr);
+}
+
+
 // Dispatches to the correct kernel function, passing the arguments.
 int32_t
 syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4, uint32_t a5)
@@ -488,6 +497,8 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
    return (int32_t)sys_time_msec();
  case SYS_net_xmit:
    return (int32_t)sys_net_xmit((uint8_t *)a1, (size_t)a2);
+ case SYS_net_recv:
+   return (int32_t)sys_net_recv((uint8_t *)a1);
  default:
    return -E_INVAL;
  }
diff --git a/lib/syscall.c b/lib/syscall.c
index 9175406..cdf674a 100644
--- a/lib/syscall.c
+++ b/lib/syscall.c
@@ -128,3 +128,9 @@ sys_net_xmit(void * addr, size_t length)
 {
  return (int) syscall(SYS_net_xmit, 0, (uint32_t)addr, (uint32_t)length, 0, 0, 0);
 }
+
+int
+sys_net_recv(void * addr)
+{
+ return (int) syscall(SYS_net_recv, 0, (uint32_t)addr, 0, 0, 0, 0);
+}
```

Receiving Packets: Network Server
-----------

> **Exercise 12**

> Implement `net/input.c`.

```diff
diff --git a/net/input.c b/net/input.c
index 4e08f0f..3e16829 100644
--- a/net/input.c
+++ b/net/input.c
@@ -13,4 +13,13 @@ input(envid_t ns_envid)
  // Hint: When you IPC a page to the network server, it will be
  // reading from it for a while, so don't immediately receive
  // another packet in to the same physical page.
+
+ while(1) {
+     while(sys_page_alloc(0, &nsipcbuf, PTE_U | PTE_P | PTE_W) < 0);
+     while((nsipcbuf.pkt.jp_len = sys_net_recv(nsipcbuf.pkt.jp_data)) < 0) {
+         // cprintf("haha\n");
+       sys_yield();
+   }
+   while (sys_ipc_try_send(ns_envid, NSREQ_INPUT, &nsipcbuf, PTE_U | PTE_P | PTE_W) < 0);
+ }
 }
```

> **Question**

> 2.  How did you structure your receive implementation? In particular, what do
>     you do if the receive queue is empty and a user environment requests the
>     next incoming packet?

Similar to transmit implementation, the driver function only tries to receive a packet from network interface card. If the hardware hasn't got a received packet in qeueu, an error code will be passed to user level porgram to handle the problem. It is the same when receive queue is empty. User level program has to choose whether to retry or do something else.

> **Challenge**

> Read about the EEPROM in the developer's manual and write the code to load
> the E1000's MAC address out of the EEPROM. Currently, QEMU's default MAC
> address is hard-coded into both your receive initialization and lwIP. Fix
> your initialization to use the MAC address you read from the EEPROM, add a
> system call to pass the MAC address to lwIP, and modify lwIP to the MAC
> address read from the card. Test your change by configuring QEMU to use a
> different MAC address.

```diff
diff --git a/GNUmakefile b/GNUmakefile
index 5e65c1a..ff70fb8 100644
--- a/GNUmakefile
+++ b/GNUmakefile
@@ -156,7 +156,7 @@ IMAGES = $(OBJDIR)/kern/kernel.img
 QEMUOPTS += -smp $(CPUS)
 QEMUOPTS += -hdb $(OBJDIR)/fs/fs.img
 IMAGES += $(OBJDIR)/fs/fs.img
-QEMUOPTS += -net user -net nic,model=e1000 -redir tcp:$(PORT7)::7 \
+QEMUOPTS += -net user -net nic,model=e1000,macaddr='DE:AD:BE:EF:12:34' -redir tcp:$(PORT7)::7 \
     -redir tcp:$(PORT80)::80 -redir udp:$(PORT7)::7 -net dump,file=qemu.pcap
 QEMUOPTS += $(QEMUEXTRA)
 
diff --git a/inc/lib.h b/inc/lib.h
index c019a25..5eba7a7 100644
--- a/inc/lib.h
+++ b/inc/lib.h
@@ -62,6 +62,7 @@ int sys_ipc_recv(void *rcv_pg);
 unsigned int sys_time_msec(void);
 int sys_net_xmit(void * addr, size_t length);
 int sys_net_recv(void * addr);
+void sys_net_get_mac(uint8_t * mac_address);
 
 // This must be inlined.  Exercise for reader: why?
 static __inline envid_t __attribute__((always_inline))
diff --git a/inc/syscall.h b/inc/syscall.h
index c48618a..7123f15 100644
--- a/inc/syscall.h
+++ b/inc/syscall.h
@@ -20,6 +20,7 @@ enum {
  SYS_time_msec,
  SYS_net_xmit,
  SYS_net_recv,
+ SYS_net_get_mac,
  NSYSCALLS
 };
 
diff --git a/kern/e1000.c b/kern/e1000.c
index 01243dd..26dd64a 100644
--- a/kern/e1000.c
+++ b/kern/e1000.c
@@ -37,8 +37,25 @@ e1000_init(){
  e1000[E1000_TIPG] = VALUEATMASK(10, E1000_TIPG_IPGT) |
            VALUEATMASK(8, E1000_TIPG_IPGR1) |
            VALUEATMASK(6, E1000_TIPG_IPGR2);
- e1000[E1000_RAL] = 0x12005452;
- e1000[E1000_RAH] = 0x00005634 | E1000_RAH_AV;
+
+ // LAB 6: Challenge: read MAC Address from EEPROM
+ e1000[E1000_EERD] = 0x0 << E1000_EEPROM_RW_ADDR_SHIFT;
+ e1000[E1000_EERD] |= E1000_EEPROM_RW_REG_START;
+ while (!(e1000[E1000_EERD] & E1000_EEPROM_RW_REG_DONE));
+ e1000[E1000_RAL] = e1000[E1000_EERD] >> 16;
+
+ e1000[E1000_EERD] = 0x1 << E1000_EEPROM_RW_ADDR_SHIFT;
+ e1000[E1000_EERD] |= E1000_EEPROM_RW_REG_START;
+ while (!(e1000[E1000_EERD] & E1000_EEPROM_RW_REG_DONE));
+ e1000[E1000_RAL] |= e1000[E1000_EERD] & 0xffff0000;
+
+ e1000[E1000_EERD] = 0x2 << E1000_EEPROM_RW_ADDR_SHIFT;
+ e1000[E1000_EERD] |= E1000_EEPROM_RW_REG_START;
+ while (!(e1000[E1000_EERD] & E1000_EEPROM_RW_REG_DONE));
+ e1000[E1000_RAH] = e1000[E1000_EERD] >> 16;
+
+ e1000[E1000_RAH] |= E1000_RAH_AV;
+
  e1000[E1000_RDBAL] = PADDR(rx_desc_buf);
  e1000[E1000_RDBAH] = 0x0;
  e1000[E1000_RDLEN] = RXRING_LEN * sizeof(struct e1000_rx_desc);
@@ -103,4 +120,9 @@ e1000_recv(uint8_t * data){
  e1000[E1000_RDT] = tail;
  real_tail = (tail + 1) % RXRING_LEN;
  return length;
+}
+
+void read_mac_address(uint8_t* mac_address){
+ *(uint32_t*)mac_address = (uint32_t)e1000[E1000_RAL];
+ *(uint16_t*)(mac_address + 4) = (uint16_t)e1000[E1000_RAH];
 }
\ No newline at end of file
diff --git a/kern/e1000.h b/kern/e1000.h
index 39ca612..e6380fd 100644
--- a/kern/e1000.h
+++ b/kern/e1000.h
@@ -21,6 +21,7 @@
  * R/clr - register is read only and is cleared when read
  * A - register array
  */
+#define E1000_EERD     0x00014 / 4  /* EEPROM Read - RW */
 #define E1000_STATUS   0x00008 / 4  /* Device Status - RO */
 #define E1000_TCTL     0x00400 / 4  /* TX Control - RW */
 #define E1000_TIPG     0x00410 / 4  /* TX Inter-packet gap -RW */
@@ -38,6 +39,10 @@
 #define E1000_RDLEN    0x02808 / 4  /* RX Descriptor Length - RW */
 #define E1000_RDH      0x02810 / 4  /* RX Descriptor Head - RW */
 #define E1000_RDT      0x02818 / 4  /* RX Descriptor Tail - RW */
+/* EEPROM Control */
+#define E1000_EEPROM_RW_REG_DONE   0x10 /* Offset to READ/WRITE done bit */
+#define E1000_EEPROM_RW_REG_START  1    /* First bit for telling part to start operation */
+#define E1000_EEPROM_RW_ADDR_SHIFT 8    /* Shift to the address bits */
 /* Transmit Control */
 #define E1000_TCTL_RST    0x00000001    /* software reset */
 #define E1000_TCTL_EN     0x00000002    /* enable tx */
@@ -188,5 +193,6 @@ volatile uint32_t * e1000;
 int e1000_attach(struct pci_func *pcif);
 int e1000_xmit(uint8_t * addr, size_t length);
 int e1000_recv(uint8_t * addr);
+void read_mac_address(uint8_t* mac_address);
 
 #endif // JOS_KERN_E1000_H
diff --git a/kern/syscall.c b/kern/syscall.c
index 45b85e5..432ea82 100644
--- a/kern/syscall.c
+++ b/kern/syscall.c
@@ -453,6 +453,13 @@ sys_net_recv(uint8_t * addr)
  return e1000_recv(addr);
 }
 
+// Get network MAC address
+static void
+sys_net_get_mac(uint8_t* mac_address){
+ user_mem_assert(curenv, mac_address, 6, PTE_U | PTE_W);
+ read_mac_address(mac_address);
+}
+
 
 // Dispatches to the correct kernel function, passing the arguments.
 int32_t
@@ -499,6 +506,9 @@ syscall(uint32_t syscallno, uint32_t a1, uint32_t a2, uint32_t a3, uint32_t a4,
    return (int32_t)sys_net_xmit((uint8_t *)a1, (size_t)a2);
  case SYS_net_recv:
    return (int32_t)sys_net_recv((uint8_t *)a1);
+ case SYS_net_get_mac:
+   sys_net_get_mac((uint8_t *)a1);
+   return 0;
  default:
    return -E_INVAL;
  }
diff --git a/lib/syscall.c b/lib/syscall.c
index cdf674a..8099d6f 100644
--- a/lib/syscall.c
+++ b/lib/syscall.c
@@ -134,3 +134,10 @@ sys_net_recv(void * addr)
 {
  return (int) syscall(SYS_net_recv, 0, (uint32_t)addr, 0, 0, 0, 0);
 }
+
+void
+sys_net_get_mac(uint8_t * mac_address)
+{
+ syscall(SYS_net_get_mac, 0, (uint32_t)mac_address, 0, 0, 0, 0);
+ return;
+}
diff --git a/net/lwip/jos/jif/jif.c b/net/lwip/jos/jif/jif.c
index 54f89ab..75de67c 100644
--- a/net/lwip/jos/jif/jif.c
+++ b/net/lwip/jos/jif/jif.c
@@ -60,13 +60,8 @@ low_level_init(struct netif *netif)
     netif->mtu = 1500;
     netif->flags = NETIF_FLAG_BROADCAST;
 
-    // MAC address is hardcoded to eliminate a system call
-    netif->hwaddr[0] = 0x52;
-    netif->hwaddr[1] = 0x54;
-    netif->hwaddr[2] = 0x00;
-    netif->hwaddr[3] = 0x12;
-    netif->hwaddr[4] = 0x34;
-    netif->hwaddr[5] = 0x56;
+    // MAC address is no longer hardcoded!
+    sys_net_get_mac(netif->hwaddr);
 }
 
 /*
```

The Web Server
-----------

> **Exercise 13**

> The web server is missing the code that deals with sending the contents of a
> file back to the client. Finish the web server by implementing `send_file`
> and `send_data`.

```diff
diff --git a/user/httpd.c b/user/httpd.c
index 01ddc3d..d13e6f9 100644
--- a/user/httpd.c
+++ b/user/httpd.c
@@ -77,6 +77,31 @@ static int
 send_data(struct http_request *req, int fd)
 {
  // LAB 6: Your code here.
+
+ char * buf;
+ int r;
+ struct Stat stat;
+
+ if ((r = fstat(fd, &stat)) < 0) {
+   die("send_data failed: fstat failed");
+ }
+
+ if (stat.st_size > 1518) {
+   die("send_data failed: size larger than 1518");
+ }
+
+ buf = malloc(stat.st_size);
+
+ if ((r = readn(fd, buf, stat.st_size)) != stat.st_size) {
+   die("send_data failed: couldn't read entire data");
+ }
+
+ if ((r = write(req->sock, buf, stat.st_size)) != stat.st_size) {
+   die("send_data failed: couldn't write all data to sock");
+ }
+ free(buf);
+ return 0;
+
  panic("send_data not implemented");
 }
 
@@ -197,12 +222,12 @@ send_error(struct http_request *req, int code)
    return -1;
 
  r = snprintf(buf, 512, "HTTP/" HTTP_VERSION" %d %s\r\n"
-            "Server: jhttpd/" VERSION "\r\n"
-            "Connection: close"
-            "Content-type: text/html\r\n"
-            "\r\n"
-            "<html><body><p>%d - %s</p></body></html>\r\n",
-            e->code, e->msg, e->code, e->msg);
+          "Server: jhttpd/" VERSION "\r\n"
+          "Connection: close"
+          "Content-type: text/html\r\n"
+          "\r\n"
+          "<html><body><p>%d - %s</p></body></html>\r\n",
+          e->code, e->msg, e->code, e->msg);
 
  if (write(req->sock, buf, r) != r)
    return -1;
@@ -223,7 +248,27 @@ send_file(struct http_request *req)
  // set file_size to the size of the file
 
  // LAB 6: Your code here.
- panic("send_file not implemented");
+ // panic("send_file not implemented");
+
+ struct Stat stat;
+
+ if ((fd = open(req->url, O_RDONLY)) < 0) {
+   send_error(req, 404);  // HTTP page not found
+   r = fd;
+   goto end;
+ }
+
+ if ((r = fstat(fd, &stat)) < 0) {
+   goto end;
+ }
+
+ if (stat.st_isdir) {
+   send_error(req, 404); // HTTP page not found
+   r = -1;
+   goto end;
+ }
+
+ file_size = stat.st_size;
 
  if ((r = send_header(req, 200)) < 0)
    goto end;
```

> **Question**

> 2.  Do you have to do anything else to ensure that this I/O
>     privilege setting is saved and restored properly when you
>     subsequently switch from one environment to another? Why?