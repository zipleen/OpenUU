//! Offline stand-in for libadb 0.9 (Android wireless debugging). The core only uses it from `local_adb.rs`,
//! which first needs an `AdbKey`. Here every way to get one returns an error, and `AdbKey` can not exist,
//! so nothing after that point can run. No sockets are opened here.
use std::fmt;

#[derive(Debug)]
pub struct Error;
impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Android debugging is not part of this build")
    }
}
impl std::error::Error for Error {}

enum Never {}

pub mod keys {
    #[derive(Clone, Copy)]
    pub struct KeyName;
    impl KeyName {
        pub fn new(_: &str) -> Result<Self, super::Error> {
            Ok(KeyName)
        }
    }
    pub mod rsa {
        pub mod rand_core {
            pub struct OsRng;
        }
    }
}

pub struct AdbKey(Never);
impl AdbKey {
    pub fn from_pkcs8_pem<R>(_: &str, _: &mut R, _: keys::KeyName) -> Result<Self, Error> {
        Err(Error)
    }
    pub fn generate<R>(_: &mut R, _: keys::KeyName) -> Result<Self, Error> {
        Err(Error)
    }
    pub fn to_pkcs8_pem(&self) -> Result<String, Error> {
        match self.0 {}
    }
}

pub struct TlsIdentity(Never);
impl TlsIdentity {
    pub fn from_key<R>(_: &AdbKey, _: &mut R) -> Result<Self, Error> {
        Err(Error)
    }
}
pub struct TlsClientConfig(Never);
impl TlsClientConfig {
    pub fn adb(_: &TlsIdentity) -> Result<Self, Error> {
        Err(Error)
    }
}
/// Wraps whatever socket the caller has; the stand-in never reads or writes it.
pub struct TokioTcp;
impl TokioTcp {
    pub fn new<T>(_: T) -> Self {
        TokioTcp
    }
}

pub mod transport {
    pub mod tls {
        pub struct MaybeTls;
        impl MaybeTls {
            pub fn plain(_: super::super::TokioTcp) -> Self {
                MaybeTls
            }
        }
    }
}

#[derive(Clone, Copy)]
pub enum Feature {
    ShellV2,
}
pub enum HostBanner<'a> {
    Features(&'a [Feature]),
}
pub struct ConnectionConfig;
impl ConnectionConfig {
    pub fn new() -> Self {
        ConnectionConfig
    }
}

/// An ADB session. Needs an `AdbKey`, which this stand-in can not make, so no value of it exists.
pub struct Connection(Never);
impl Connection {
    pub async fn connect_tls(
        _: transport::tls::MaybeTls,
        key: &mut AdbKey,
        _: HostBanner<'_>,
        _: ConnectionConfig,
        _: &TlsClientConfig,
    ) -> Result<Self, Error> {
        match key.0 {}
    }
}

pub mod pairing {
    use super::*;
    #[derive(Debug)]
    pub enum PairingError {
        WrongCode,
        Other,
    }
    impl fmt::Display for PairingError {
        fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
            f.write_str("pairing is not part of this build")
        }
    }
    pub struct Paired {
        pub guid: String,
    }
    pub async fn pair<R>(
        _: &mut transport::tls::MaybeTls,
        _: &TlsClientConfig,
        key: &AdbKey,
        _: &str,
        _: &mut R,
    ) -> Result<Paired, PairingError> {
        match key.0 {}
    }
}

pub mod shell {
    pub mod v1 {
        pub async fn exec(conn: &mut super::super::Connection, _: &str, _: &mut [u8]) -> Result<usize, super::super::Error> {
            match conn.0 {}
        }
    }
}
