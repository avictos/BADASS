# Part 3 — Spine-Leaf VXLAN Overlay with MP-BGP EVPN Control Plane (RFC 7432)

> **Project:** BADASS (*BGP At Doors of Autonomous Systems is Simple*) — 42 Network / Systems Engineering
> **Stack:** FRRouting (`bgpd`, `ospfd`, `zebra`), Linux Kernel Networking (`vxlan`, `bridge`), `iproute2`, GNS3, Docker, Wireshark

## Overview

This module upgrades the Layer 2 VXLAN overlay from Part 2 by replacing data-plane multicast flood-and-learn (`239.1.1.1`) with an **MP-BGP EVPN (RFC 7432)** control plane across a **Spine-Leaf data center fabric**.

Instead of flooding ARP broadcasts to discover remote MAC addresses, Leaf VTEPs dynamically advertise host MAC reachability (**EVPN Type-2**) and VNI membership (**EVPN Type-3**) over iBGP to a central **Spine Route Reflector**, which distributes those mappings to populate each Leaf's kernel VXLAN Forwarding Database (**FDB**) automatically.

### Key Engineering Concepts Demonstrated

* **Three-Plane Spine-Leaf Fabric:** Clean separation between an **OSPF** L3 underlay, an **MP-BGP EVPN** control plane, and a **VXLAN** L2 overlay data plane.
* **Resilient Loopback VTEPs (`/32`):** Binding BGP peering (`update-source lo`) and VXLAN tunnel endpoints (`local 1.1.1.x`) to OSPF-advertised Loopback interfaces rather than physical links.
* **Dynamic BGP Route Reflection:** Configuring `bgp listen range 1.1.1.0/24` with `route-reflector-client` on the Spine so Leaf routers peer dynamically without $O(N^2)$ full-mesh neighbor definitions.
* **Control-Plane MAC Learning (`nolearning`):** Disabling Linux data-plane MAC learning on `vxlan10` so `bgpd` $\rightarrow$ `zebra` $\rightarrow$ Netlink deterministically programs the kernel VXLAN FDB.

---

## Network Architecture & Topology

```text
                       +-----------------------------------+
                       |        _kzegani-1 (Spine/RR)      |
                       |           lo: 1.1.1.1/32          |
                       |   OSPF Area 0 + iBGP AS 1 (RR)    |
                       +---+-------------+-------------+---+
                     eth0  |       eth1  |       eth2  |
              10.1.1.1/30  | 10.1.1.5/30 | 10.1.1.9/30 |
                           |             |             |
              10.1.1.2/30  | 10.1.1.6/30 | 10.1.1.10/30|
                     eth0  |       eth1  |       eth2  |
         +-----------------+     +-------+-------+     +-----------------+
         |                       |                                       |
+--------+---------+    +--------+---------+                    +--------+---------+
| _kzegani-2 (L1)  |    | _kzegani-3 (L2)  |                    | _kzegani-4 (L3)  |
|  lo: 1.1.1.2/32  |    |  lo: 1.1.1.3/32  |                    |  lo: 1.1.1.4/32  |
| br0(eth1+vxlan10)|    | br0(eth0+vxlan10)|                    | br0(eth0+vxlan10)|
+--------+---------+    +--------+---------+                    +--------+---------+
         | eth1                  | eth0                                  | eth0
         |                       |                                       |
         | eth1                  | eth0                                  | eth0
+--------+---------+    +--------+---------+                    +--------+---------+
|  host_kzegani-1  |    |  host_kzegani-2  |                    |  host_kzegani-3  |
|   20.1.1.1/24    |    |   20.1.1.2/24    |                    |   20.1.1.3/24    |
+------------------+    +------------------+                    +------------------+
```

### Addressing & Protocol Planes

| Plane                   | Protocol / Mechanism            | Node / Interface                                  | IP Address / Identifier                           |
| ----------------------- | ------------------------------- | ------------------------------------------------- | ------------------------------------------------- |
| **Underlay (L3)** | OSPF Area 0 (`lo`)            | `_kzegani-1` .. `_kzegani-4`                  | `1.1.1.1/32` .. `1.1.1.4/32`                  |
| **Underlay (L3)** | OSPF Area 0 (P2P Links)         | Spine $\leftrightarrow$ Leaves                  | `10.1.1.0/30`, `10.1.1.4/30`, `10.1.1.8/30` |
| **Control Plane** | iBGP (`AS 1`, `l2vpn evpn`) | Spine RR (`1.1.1.1`) $\leftrightarrow$ Leaves | Dynamic peer group (`1.1.1.0/24`)               |
| **Overlay (L2)**  | VXLAN (`nolearning`)          | `vxlan10` + `br0` on Leaves                   | **VNI `10**` (UDP Port `4789`)                |
| **Overlay (L2)**  | Tenant Host Subnet              | `host_kzegani-1` .. `-3`                      | `20.1.1.1/24`, `20.1.1.2/24`, `20.1.1.3/24` |

---

## Control & Data Plane Workflow

1. **Underlay Convergence (OSPF):** `ospfd` exchanges LSAs across the `/30` point-to-point links and installs `/32` routes for every router's Loopback (`1.1.1.1`–`1.1.1.4`) into each Linux kernel FIB.
2. **EVPN Peering & Type-3 Routes:** Leaf `bgpd` daemons open TCP port `179` sessions from their Loopbacks to `1.1.1.1`. With `advertise-all-vni` enabled, each Leaf announces an **EVPN Type-3 (Inclusive Multicast Ethernet Tag)** route declaring membership in **VNI 10**.
3. **Automatic MAC Discovery (EVPN Type-2 Routes):** When `host_kzegani-1` (`20.1.1.1`) comes online on `_kzegani-2`'s `br0`, `_kzegani-2` detects its MAC locally and advertises an **EVPN Type-2 (MAC/IP Advertisement)** route (`Next Hop: 1.1.1.2`) to the Spine RR. The Spine reflects this route unchanged to `_kzegani-3` and `_kzegani-4`, which install `MAC_host1 -> dst 1.1.1.2` directly into their kernel VXLAN FDB.
4. **Encapsulated Data Forwarding:** When `host_kzegani-1` pings `host_kzegani-3` (`20.1.1.3`), `_kzegani-2` encapsulates the frame inside UDP `4789` (`VNI 10`) between VTEP Loopbacks `1.1.1.2` and `1.1.1.4`:

| Outer Ethernet Header        | Outer IPv4 Header                      | UDP Header                             | VXLAN Header                           | Original Inner Ethernet Frame   |
| ---------------------------- | -------------------------------------- | -------------------------------------- | -------------------------------------- | ------------------------------- |
| `L1_MAC -> Spine_MAC`      | `1.1.1.2 -> 1.1.1.4`                 | `DstPort: 4789`                      | `VNI = 10`                           | `H1_MAC -> H3_MAC`            |
| *Routed via OSPF Underlay* | *Added by Leaf 1 VTEP (`vxlan10`)* | *Added by Leaf 1 VTEP (`vxlan10`)* | *Added by Leaf 1 VTEP (`vxlan10`)* | *Created by `host_kzegani-1*` |

---

## Repository Files

* `kzegani-1` — Spine / Route Reflector (`1.1.1.1/32`): OSPF Area 0 + dynamic iBGP `l2vpn evpn` Route Reflector
* `kzegani-2` — Leaf 1 VTEP (`1.1.1.2/32`): OSPF, BGP EVPN (`advertise-all-vni`), `br0` + `vxlan10` (`nolearning`)
* `kzegani-3` — Leaf 2 VTEP (`1.1.1.3/32`): OSPF, BGP EVPN (`advertise-all-vni`), `br0` + `vxlan10` (`nolearning`)
* `kzegani-4` — Leaf 3 VTEP (`1.1.1.4/32`): OSPF, BGP EVPN (`advertise-all-vni`), `br0` + `vxlan10` (`nolearning`)
* `kzegani-1_host` / `kzegani-2_host` / `kzegani-3_host` — Overlay tenant endpoints (`20.1.1.1/24` – `20.1.1.3/24`)

---

## Verification & Diagnostics

```bash
# 1. Verify OSPF underlay adjacencies & loopback reachability (on Spine/Leaves)
vtysh -c "show ip ospf neighbor"
vtysh -c "show ip route ospf"

# 2. Verify dynamic BGP EVPN sessions & Type-2 / Type-3 routes
vtysh -c "show bgp l2vpn evpn summary"
vtysh -c "show bgp l2vpn evpn"

# 3. Confirm BGP-populated remote VTEP entries in the Linux kernel FDB (on Leaves)
bridge fdb show dev vxlan10

# 4. Validate end-to-end overlay connectivity across VTEPs (from host_kzegani-1)
ping -c 4 20.1.1.2
ping -c 4 20.1.1.3
```
