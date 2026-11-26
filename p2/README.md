# Part 2 — Layer 2 VXLAN Overlay Network (RFC 7348)

> **Project:** BADASS (*BGP At Doors of Autonomous Systems is Simple*) — 42 Network / Systems Engineering
> **Stack:** Linux Kernel Networking (`vxlan`, `bridge`), `iproute2`, GNS3, Docker, Wireshark

## Overview

This module demonstrates how to extend a **Layer 2 broadcast domain** across an isolated **Layer 3 IP infrastructure** using **VXLAN (Virtual Extensible LAN, RFC 7348)**.

Two containerized hosts (`kzegani-1_host` and `kzegani-2_host`) separated by two Linux routers (`VTEPs`) and a transit switch communicate as if plugged into the same physical Ethernet switch—without modifying the underlying IP transport network.

### Key Engineering Concepts Demonstrated

* **Underlay / Overlay Separation:** Decoupling physical IP transport (`10.1.1.0/24`) from tenant Layer 2 virtual networking (`30.1.1.0/24`, **VNI 10**).
* **Kernel-Space Packet Encapsulation:** Configuring Linux VXLAN Tunnel Endpoints (**VTEPs**) via `iproute2` to encapsulate L2 Ethernet frames inside **UDP port `4789`**.
* **Linux Virtual Bridging (`br0`):** Enslaving physical/virtual host interfaces (`eth1`) and tunnel interfaces (`vxlan10`) into a unified kernel forwarding database (**FDB**).
* **Static Unicast vs. Dynamic Multicast VTEP Discovery:** Implementing both point-to-point static VTEP peering and dynamic MAC learning over IPv4 multicast (`239.1.1.1`).

---

## Network Architecture & Topology

```text
+--------------------+                                            +--------------------+
|   kzegani-1_host   |                                            |   kzegani-2_host   |
|  eth1: 30.1.1.1/24 |                                            |  eth1: 30.1.1.2/24 |
+---------+----------+                                            +---------+----------+
          |  [Overlay L2: 30.1.1.0/24 — VNI 10]                             |
          |                                                                 |
+---------+----------+                                            +---------+----------+
|   Router 1 (VTEP)  |                                            |   Router 2 (VTEP)  |
|   br0 (eth1 +      |                                            |   br0 (eth1 +      |
|        vxlan10)    |                                            |        vxlan10)    |
|  eth0: 10.1.1.1/24 |                                            |  eth0: 10.1.1.2/24 |
+---------+----------+                                            +---------+----------+
          |                                                                 |
          |          [Underlay L3: 10.1.1.0/24 — UDP Port 4789]             |
          +---------------------> [ L2 Switch ] <---------------------------+
```

### Addressing & Plane Separation

| Plane                   | Purpose                    | Node / Interface              | IP Address / ID               |
| ----------------------- | -------------------------- | ----------------------------- | ----------------------------- |
| **Underlay (L3)** | IP transport between VTEPs | `Router 1` (`eth0`)       | `10.1.1.1/24`               |
| **Underlay (L3)** | IP transport between VTEPs | `Router 2` (`eth0`)       | `10.1.1.2/24`               |
| **Overlay (L2)**  | Virtual Ethernet segment   | `VXLAN` (`vxlan10`)       | **VNI `10**` (UDP `4789`) |
| **Overlay (L2)**  | Tenant host endpoint       | `kzegani-1_host` (`eth1`) | `30.1.1.1/24`               |
| **Overlay (L2)**  | Tenant host endpoint       | `kzegani-2_host` (`eth1`) | `30.1.1.2/24`               |

---

## Packet Encapsulation Flow

When `kzegani-1_host` (`30.1.1.1`) pings `kzegani-2_host` (`30.1.1.2`), the Linux kernel on `Router 1` encapsulates the original frame before transmitting it across `eth0`:

| **Outer Ethernet Header**          | **Outer IPv4 Header**              | **UDP Header**                     | **VXLAN Header**                   | **Original Inner Ethernet Frame** |
| ---------------------------------------- | ---------------------------------------- | ---------------------------------------- | ---------------------------------------- | --------------------------------------- |
| `R1_MAC -> R2_MAC`                     | `10.1.1.1 -> 10.1.1.2`                 | `DstPort: 4789`                        | `VNI = 10`                             | `H1_MAC -> H2_MAC`                    |
| *Added by Router 1 VTEP (`vxlan10`)* | *Added by Router 1 VTEP (`vxlan10`)* | *Added by Router 1 VTEP (`vxlan10`)* | *Added by Router 1 VTEP (`vxlan10`)* | *Created by`kzegani-1_host`*        |

1. **Ingress (`eth1` $\rightarrow$ `br0`):** `Router 1` receives the raw Ethernet frame from `kzegani-1_host` on `eth1`. Because `eth1` is enslaved to `br0`, the kernel bridge forwards the frame to its second port, `vxlan10`.
2. **Encapsulation (`vxlan10`):** The kernel `vxlan` driver prepends an 8-byte VXLAN header (`VNI 10`), an 8-byte UDP header (`Dst Port 4789`), and a 20-byte outer IP header (`10.1.1.1` $\rightarrow$ `10.1.1.2` or multicast `239.1.1.1`).
3. **Decapsulation (`Router 2`):** `Router 2` receives the UDP `4789` datagram on `eth0`, strips the outer headers, maps `VNI 10` to its local `vxlan10` interface, and forwards the inner Ethernet frame across `br0` $\rightarrow$ `eth1` to `kzegani-2_host`.

---

## Implementation Modes & Repository Files

This directory includes configuration scripts for both VTEP discovery modes:

### 1. Static Point-to-Point Unicast Mode (`*_s`)

Explicitly binds each VTEP to its peer's underlay IP (`remote 10.1.1.2` / `remote 10.1.1.1`). Suitable for point-to-point topologies without multicast routing.

* `kzegani-1_s` — Router 1 static VTEP configuration
* `kzegani-2_s` — Router 2 static VTEP configuration

### 2. Dynamic Multicast Group Mode (`*_g`)

Subscribes both VTEPs to IPv4 multicast group **`239.1.1.1`** (`group 239.1.1.1`). Broadcast, Unknown Unicast, and Multicast (BUM) traffic—such as initial ARP requests—is encapsulated to `239.1.1.1`, allowing VTEPs to dynamically learn remote MAC-to-VTEP mappings in their kernel FDB without manual peer hardcoding.

* `kzegani-1_g` — Router 1 multicast VTEP configuration
* `kzegani-2_g` — Router 2 multicast VTEP configuration

### 3. End-Host Configurations (`*_host`)

* `kzegani-1_host` — Configures `30.1.1.1/24` on `eth1`
* `kzegani-2_host` — Configures `30.1.1.2/24` on `eth1`

---

## Verification & Diagnostics

The setup is validated using standard Linux networking inspection tools and Wireshark packet captures on the underlay interface (`eth0`):

```bash
# Inspect VXLAN interface parameters (VNI, group/remote IP, UDP port 4789)
ip -d link show vxlan10

# Verify local and dynamically learned remote MAC addresses in the bridge FDB
bridge fdb show br br0

# Validate end-to-end Layer 2 overlay connectivity across the Layer 3 underlay
ping -c 4 30.1.1.2

```
