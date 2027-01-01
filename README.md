# blood_tun

Opens a TUN device, a network interface whose raw IP packets come to your program, for
[Blood](https://github.com/anomalyco/blood) on macOS (`utun`) and Linux (`/dev/net/tun`). Packets
look the same on both, nothing is copied twice, and reading and sending use no heap.

## Install

```sh
blood pkg add github:sting8k/blood-tun@v0.3.0 --name blood_tun --allow-ffi
```

`--allow-ffi` lets the package make these system calls and no others: `socket`, `connect`, `open`, `ioctl`,
`getsockopt`, `fcntl`, `read`, `write`, `close`, `poll` and `clock_gettime`.

## Use

```blood
namespace demo

/// Sends every packet back where it came from, until something arrives at `stop`.
pub fn echo(t: blood_tun.Tun, stop: std.os.Fd) needs { blood_tun.Kernel } fails { std.sys.IoError } {
    let buf: [u8; 2048] = [0; 2048]
    let at = blood_tun.Tun.HEADROOM
    while t.wait([stop.borrow()], .None)? is .Some(ready) && !ready.lent(0) {
        while t.recv(mut buf, at)? is .Some(packet) {
            let end = at + packet.len()
            let _ = t.send(mut buf[..end], at)?
        }
    }
}
```

`main` opens the device and provides `blood_tun.Live`:

```blood
provide { blood_tun.Live } {
    let t = blood_tun.Tun.open("")?     // or "utun7" on macOS, "tun0" on Linux
    defer blood_tun.Tun.close(move t)
    // t.name(), t.mtu()?
}
```

In your `package.blood`, the dependency needs `allow_ffi: true`:
`Dep { name: "blood_tun", source: ..., allow_ffi: true, caps: [] }`.

**That grant reaches further than TUN devices.** Any code with `needs { blood_tun.Kernel }` or
`needs { blood_tun.Sys }` can open any path and read or write any file descriptor, even in a package
with `caps: []`. Provide `Live` only around the code that handles the device.

- **The offset:** a packet starts at `buf[offset]`, and the 4 bytes before it
  (`Tun.HEADROOM`) must be free: macOS puts a header there, which you never see. A larger offset
  leaves room for a header of your own. An offset below 4 traps on both systems.
- **Buffer size:** the offset plus the MTU. The system cuts off a longer packet without a word.
- **`recv`** gives `.None` when no packet is waiting. **`send`** gives `false` when the system has
  no room, and fails with `IoKind.Invalid` for a packet that is empty or neither IPv4 nor IPv6.
- **Waiting:** `wait` returns when the device or one of the descriptors you lend it, at most 15, can be
  read, and `.None` when the time is up. One that is closed or broken counts as ready, and reading from it
  says so. Lend it your sockets; `ready.lent(0)` is the first. To end a wait from elsewhere, lend a socket
  for that and send something to it, as `example/main.blood` does.
- **With `std.sys.Poll` instead:** `t.duplicate()` gives a second descriptor to register there. Only Blood's
  `std.os.Libc` can make one, so your program then needs `ffi: Ffi {}` in its `package.blood`, and any code
  in it can ask for all of libc. Close it as well: until then the device stays open.
- **Tests:** put your own layer in place of `Kernel`, as `tun_tests.blood` does.

`open` fails with `NoPermission`, `NameInUse`, `BadName`, `Unsupported` or `Failed { call, errno }`.
macOS wants root. Linux wants `CAP_NET_ADMIN`, or a persistent device that belongs to the user.

## From 0.2

`Tun.fd` is gone: since Blood 0.0.29 only `std.os.Libc` can make the descriptor it returned. Wait with
`wait`, which needs no more than `recv` does:

```blood
// 0.2
std.sys.Poll.register_fd(mut poll, t.fd(), std.sys.Token { raw: 1 }, std.sys.Interest.of(.Readable))?
let _ = std.sys.Poll.wait(mut poll, mut events, .Some(500_000_000))?
// 0.3
let ready = t.wait([socket.borrow()], .Some(500_000_000))?
```

A layer of your own for `Kernel` needs two more functions, `poll` and `clock_gettime`.

## What it does not do

It sets no address or route and does not bring the interface up, and until someone does, no
packets flow; on Linux `send` then fails with `EIO`. With the name from `t.name()`:

```sh
sudo ifconfig utun7 inet 192.0.2.1 192.0.2.2 up                              # macOS
sudo ip addr add 192.0.2.1/24 dev tun0 && sudo ip link set tun0 up           # Linux
```

There are no batches, segmentation offloads or events for a changed MTU or link. `mtu` opens a
socket for one call without close-on-exec, so a child started at that moment inherits it.

## Checked on a real device

`blood test` needs no privileges and no device: a fake kernel stands in for both systems. Two
scripts check the real thing by answering pings with `example/main.blood`. Read them before you
run them, since they need privileges:

| | Run | Needs | Last result |
|---|---|---|---|
| macOS | `blood build tun_example.main -o example/tunping`, then `sudo example/macos-test.sh` | root | passed on arm64 |
| Linux | `example/build-linux.sh`, then `example/linux-test.sh` | Docker, with `NET_ADMIN` and `/dev/net/tun` in a container without network | passed on arm64 |

Both runs covered opening by name, a taken name, the MTU, waiting, and receiving and
sending IPv4. IPv6 is less proven: the Linux run received it, but only the fake kernel has seen it
sent, or received on macOS. Not checked at all: x86-64, and persistent Linux devices.
