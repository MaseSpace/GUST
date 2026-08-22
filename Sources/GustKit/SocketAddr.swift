import Foundation

/// Builds a `sockaddr_un` for a UNIX socket path.
///
/// Writing into `sun_path` while also asking for its size counts as overlapping
/// access in Swift, so the size is captured up front and the tuple is filled
/// through a rebound pointer.
public func gustSocketAddress(_ path: String) -> sockaddr_un {
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    let capacity = MemoryLayout.size(ofValue: addr.sun_path)
    withUnsafeMutablePointer(to: &addr.sun_path) { tuplePtr in
        tuplePtr.withMemoryRebound(to: CChar.self, capacity: capacity) { dst in
            path.withCString { src in _ = strncpy(dst, src, capacity - 1) }
        }
    }
    return addr
}

public func gustWithSockaddr<R>(_ addr: inout sockaddr_un,
                                _ body: (UnsafePointer<sockaddr>, socklen_t) -> R) -> R {
    withUnsafePointer(to: &addr) { p in
        p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sp in
            body(sp, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
}
