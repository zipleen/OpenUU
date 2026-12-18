//! Offline stand-in for iroh 1.5. Keys and addresses are the real ones from `iroh-base` (Ed25519 for the login
//! proof, no fake crypto). Everything that would open an endpoint or a connection fails or does not exist:
//! `Builder::bind` returns an error, and `Endpoint`, `Connection`, `Incoming`, `SendStream` and `RecvStream` have
//! no values, so any code that uses one is unreachable by type.
use std::net::SocketAddr;

pub use iroh_base::{EndpointAddr, EndpointId, KeyParsingError, PublicKey, RelayUrl, SecretKey, Signature, TransportAddr};

#[derive(Clone)]
enum Never {}

#[derive(Debug)]
pub struct Error;
impl std::fmt::Display for Error {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str("internet transport is not part of this build")
    }
}
impl std::error::Error for Error {}

/// Same shape as iroh's `Watcher`: a current value.
pub trait Watcher {
    type Value;
    fn get(&mut self) -> Self::Value;
}

pub enum RelayMode {
    Disabled,
    Custom(RelayMap),
}
pub struct RelayMap;
impl FromIterator<RelayConfig> for RelayMap {
    fn from_iter<I: IntoIterator<Item = RelayConfig>>(_: I) -> Self {
        RelayMap
    }
}
#[derive(Clone)]
pub struct RelayConfig {
    pub url: RelayUrl,
}
impl RelayConfig {
    pub fn new(url: RelayUrl, _: Option<u16>) -> Self {
        RelayConfig { url }
    }
    pub fn with_auth_token(self, _: &str) -> Self {
        self
    }
}
impl From<RelayUrl> for RelayConfig {
    fn from(url: RelayUrl) -> Self {
        RelayConfig { url }
    }
}

pub mod tls {
    use std::sync::Arc;
    pub struct CaTlsConfig;
    type Verifier = Arc<dyn std::any::Any + Send + Sync>;
    impl CaTlsConfig {
        pub fn custom_server_cert_verifier(_: Arc<dyn Fn(&()) -> Result<Verifier, super::Error> + Send + Sync>) -> Self {
            CaTlsConfig
        }
    }
}

#[derive(Clone)]
pub struct Endpoint(Never);
impl Endpoint {
    pub fn builder<P>(_: P) -> endpoint::Builder {
        endpoint::Builder
    }
}

pub mod endpoint {
    use super::*;
    use std::fmt;
    use std::sync::Arc;
    use std::time::Duration;

    pub mod presets {
        pub struct Minimal;
        pub struct N0;
    }
    pub enum PortmapperConfig {
        Disabled,
    }
    #[derive(Default)]
    pub struct BindOpts;
    impl BindOpts {
        pub fn set_is_required(self, _: bool) -> Self {
            self
        }
    }
    #[derive(Clone, Copy, Debug, PartialEq, Eq)]
    pub struct VarInt(u32);
    impl VarInt {
        pub fn from_u32(v: u32) -> Self {
            VarInt(v)
        }
        pub fn into_inner(self) -> u64 {
            self.0 as u64
        }
    }
    impl From<u32> for VarInt {
        fn from(v: u32) -> Self {
            VarInt(v)
        }
    }

    #[derive(Clone)]
    pub struct QuicTransportConfig;
    pub struct QuicTransportConfigBuilder;
    impl QuicTransportConfig {
        pub fn builder() -> QuicTransportConfigBuilder {
            QuicTransportConfigBuilder
        }
    }
    impl QuicTransportConfigBuilder {
        pub fn initial_mtu(self, _: u16) -> Self {
            self
        }
        pub fn min_mtu(self, _: u16) -> Self {
            self
        }
        pub fn initial_rtt(self, _: Duration) -> Self {
            self
        }
        pub fn keep_alive_interval(self, _: Duration) -> Self {
            self
        }
        pub fn max_idle_timeout(self, _: Option<IdleTimeout>) -> Self {
            self
        }
        pub fn stream_receive_window(self, _: VarInt) -> Self {
            self
        }
        pub fn receive_window(self, _: VarInt) -> Self {
            self
        }
        pub fn send_window(self, _: u64) -> Self {
            self
        }
        pub fn build(self) -> QuicTransportConfig {
            QuicTransportConfig
        }
    }
    pub struct IdleTimeout;
    impl TryFrom<Duration> for IdleTimeout {
        type Error = Error;
        fn try_from(_: Duration) -> Result<Self, Error> {
            Ok(IdleTimeout)
        }
    }

    /// Collects settings and ignores them. `bind` always fails.
    /// Stand-in: the window host makes no network report.
    #[derive(Debug, Default, Clone)]
    pub struct NetReportConfig {
        pub captive_portal_check: bool,
    }
    pub struct Builder;
    impl Builder {
        pub fn net_report_config(self, _: NetReportConfig) -> Self {
            self
        }
        pub fn clear_address_lookup(self) -> Self {
            self
        }
        pub fn relay_mode(self, _: RelayMode) -> Self {
            self
        }
        pub fn ca_tls_config(self, _: tls::CaTlsConfig) -> Self {
            self
        }
        pub fn secret_key(self, _: SecretKey) -> Self {
            self
        }
        pub fn alpns(self, _: Vec<Vec<u8>>) -> Self {
            self
        }
        pub fn transport_config(self, _: QuicTransportConfig) -> Self {
            self
        }
        pub fn portmapper_config(self, _: PortmapperConfig) -> Self {
            self
        }
        pub fn bind_addr_with_opts(self, _: SocketAddr, _: BindOpts) -> Result<Self, Error> {
            Err(Error)
        }
        pub fn external_addr(self, _: SocketAddr) -> Self {
            self
        }
        pub async fn bind(self) -> Result<Endpoint, Error> {
            Err(Error)
        }
    }

    impl Endpoint {
        pub async fn accept(&self) -> Option<Incoming> {
            match self.0 {}
        }
        pub fn addr(&self) -> EndpointAddr {
            match self.0 {}
        }
        pub fn id(&self) -> EndpointId {
            match self.0 {}
        }
        pub fn is_closed(&self) -> bool {
            match self.0 {}
        }
        pub fn bound_sockets(&self) -> Vec<SocketAddr> {
            match self.0 {}
        }
        pub async fn online(&self) {
            match self.0 {}
        }
        pub fn watch_addr(&self) -> AddrWatcher {
            match self.0 {}
        }
        pub async fn network_change(&self) {
            match self.0 {}
        }
        pub async fn add_external_addr(&self, _: SocketAddr) {
            match self.0 {}
        }
        pub async fn remove_external_addr(&self, _: &SocketAddr) -> bool {
            match self.0 {}
        }
        pub async fn close(&self) {
            match self.0 {}
        }
        pub async fn connect(&self, _: impl Into<EndpointAddr>, _: &[u8]) -> Result<Connection, Error> {
            match self.0 {}
        }
    }

    pub struct AddrWatcher(Never);
    impl AddrWatcher {
        pub async fn updated(&mut self) -> Result<EndpointAddr, Error> {
            match self.0 {}
        }
    }
    impl Watcher for AddrWatcher {
        type Value = EndpointAddr;
        fn get(&mut self) -> EndpointAddr {
            match self.0 {}
        }
    }

    pub struct Incoming(Never);
    impl std::future::IntoFuture for Incoming {
        type Output = Result<Connection, Error>;
        type IntoFuture = std::future::Ready<Self::Output>;
        fn into_future(self) -> Self::IntoFuture {
            match self.0 {}
        }
    }

    #[derive(Clone)]
    pub struct Connection(Never);
    pub struct SendStream(Never);
    pub struct RecvStream(Never);

    pub struct Side;
    impl Side {
        pub fn is_client(&self) -> bool {
            false
        }
    }
    pub struct Stats {
        pub rtt: Duration,
        pub sent_bytes: u64,
        pub sent_packets: u64,
        pub lost_packets: u64,
    }
    pub struct Path(Never);
    impl Path {
        pub fn is_selected(&self) -> bool {
            match self.0 {}
        }
        pub fn is_relay(&self) -> bool {
            match self.0 {}
        }
        pub fn is_ip(&self) -> bool {
            match self.0 {}
        }
        pub fn rtt(&self) -> Duration {
            match self.0 {}
        }
        pub fn remote_addr(&self) -> &TransportAddr {
            match self.0 {}
        }
        pub fn stats(&self) -> Stats {
            match self.0 {}
        }
    }
    pub struct PathList(Vec<Path>);
    impl PathList {
        pub fn iter(&self) -> std::slice::Iter<'_, Path> {
            self.0.iter()
        }
        pub fn len(&self) -> usize {
            self.0.len()
        }
    }
    pub struct PathsStream(Never);
    impl PathsStream {
        pub async fn wait_any(&mut self, _: impl Fn(&Path) -> bool) -> Option<()> {
            match self.0 {}
        }
        pub async fn wait_none(&mut self, _: impl Fn(&Path) -> bool) -> Option<()> {
            match self.0 {}
        }
    }

    impl Connection {
        pub fn remote_id(&self) -> EndpointId {
            match self.0 {}
        }
        pub fn alpn(&self) -> &[u8] {
            match self.0 {}
        }
        pub fn side(&self) -> Side {
            match self.0 {}
        }
        pub fn paths(&self) -> PathList {
            match self.0 {}
        }
        pub fn paths_stream(&self) -> PathsStream {
            match self.0 {}
        }
        pub fn close_reason(&self) -> Option<ConnectionError> {
            match self.0 {}
        }
        pub async fn closed(&self) {
            match self.0 {}
        }
        pub fn close(&self, _: VarInt, _: &[u8]) {
            match self.0 {}
        }
        pub fn export_keying_material(&self, _: &mut [u8], _: &[u8], _: &[u8]) -> Result<(), Error> {
            match self.0 {}
        }
        pub async fn open_uni(&self) -> Result<SendStream, Error> {
            match self.0 {}
        }
        pub async fn accept_uni(&self) -> Result<RecvStream, Error> {
            match self.0 {}
        }
        pub async fn open_bi(&self) -> Result<(SendStream, RecvStream), Error> {
            match self.0 {}
        }
        pub async fn accept_bi(&self) -> Result<(SendStream, RecvStream), Error> {
            match self.0 {}
        }
    }
    impl SendStream {
        pub async fn write_all(&mut self, _: &[u8]) -> Result<(), Error> {
            match self.0 {}
        }
        pub fn finish(&mut self) -> Result<(), Error> {
            match self.0 {}
        }
        pub fn reset(&mut self, _: VarInt) -> Result<(), Error> {
            match self.0 {}
        }
        pub fn set_priority(&self, _: i32) -> Result<(), Error> {
            match self.0 {}
        }
    }
    impl RecvStream {
        pub async fn read(&mut self, _: &mut [u8]) -> Result<Option<usize>, ReadError> {
            match self.0 {}
        }
        pub async fn read_exact(&mut self, _: &mut [u8]) -> Result<(), ReadExactError> {
            match self.0 {}
        }
        pub fn stop(&mut self, _: VarInt) -> Result<(), Error> {
            match self.0 {}
        }
    }
    impl Incoming {
        pub fn refuse(self) {
            match self.0 {}
        }
    }

    #[derive(Debug)]
    pub enum ConnectionError {
        ApplicationClosed(ApplicationClose),
    }
    #[derive(Debug)]
    pub struct ApplicationClose {
        pub error_code: VarInt,
        pub reason: Arc<[u8]>,
    }
    impl fmt::Display for ConnectionError {
        fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
            f.write_str("closed")
        }
    }
    #[derive(Debug)]
    pub enum ReadError {
        ConnectionLost(ConnectionError),
        Other,
    }
    impl fmt::Display for ReadError {
        fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
            f.write_str("read failed")
        }
    }
    #[derive(Debug)]
    pub enum ReadExactError {
        ReadError(ReadError),
        FinishedEarly(usize),
    }
    impl fmt::Display for ReadExactError {
        fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
            f.write_str("read failed")
        }
    }
}
