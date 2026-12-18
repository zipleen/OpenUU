//! Offline stand-in for str0m 0.26 (WebRTC for browser clients). `SdpOffer::from_sdp_string` always fails and
//! `SdpOffer` can not be made any other way, so `accept_offer` can never be called. The other types are inert:
//! they open no socket and hold no state.
use std::fmt;
use std::net::SocketAddr;
use std::sync::Arc;
use std::time::{Duration, Instant};

#[derive(Debug)]
pub struct Error;
impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("WebRTC is not part of this build")
    }
}
impl std::error::Error for Error {}

#[derive(Clone)]
enum Never {}

pub mod crypto {
    pub struct CryptoProvider;
    pub fn from_feature_flags() -> CryptoProvider {
        CryptoProvider
    }
}

pub mod net {
    use super::*;
    #[derive(Clone, Copy, Debug)]
    pub enum Protocol {
        Udp,
    }
    pub struct Receive<'a>(&'a [u8]);
    impl<'a> Receive<'a> {
        pub fn new(_: Protocol, _: SocketAddr, _: SocketAddr, _: &'a [u8]) -> Result<Self, Error> {
            Err(Error)
        }
    }
    pub struct Transmit {
        pub source: SocketAddr,
        pub destination: SocketAddr,
        pub contents: Vec<u8>,
    }
}

pub mod channel {
    #[derive(Clone, Copy, Debug, PartialEq, Eq)]
    pub struct ChannelId(u16);
}

pub mod change {
    use super::*;
    pub struct SdpOffer(Never);
    impl SdpOffer {
        pub fn from_sdp_string(_: &str) -> Result<Self, Error> {
            Err(Error)
        }
    }
    pub struct SdpAnswer(Never);
    impl SdpAnswer {
        pub fn to_sdp_string(&self) -> String {
            match self.0 {}
        }
    }
    pub struct SdpApi;
    impl SdpApi {
        pub fn accept_offer(self, offer: SdpOffer) -> Result<SdpAnswer, Error> {
            match offer.0 {}
        }
    }
}

#[derive(Clone)]
pub struct Candidate(Never);
impl Candidate {
    pub fn host(_: SocketAddr, _: net::Protocol) -> Result<Self, Error> {
        Err(Error)
    }
    pub fn server_reflexive(_: SocketAddr, _: SocketAddr, _: net::Protocol) -> Result<Self, Error> {
        Err(Error)
    }
    pub fn from_sdp_string(_: &str) -> Result<Self, Error> {
        Err(Error)
    }
    pub fn to_sdp_string(&self) -> String {
        match self.0 {}
    }
}

#[derive(Debug)]
pub enum IceConnectionState {
    Disconnected,
}

pub struct ChannelData {
    pub id: channel::ChannelId,
    pub data: Vec<u8>,
}
pub struct CandidateAddr {
    pub addr: SocketAddr,
}
pub struct CandidatePair {
    pub remote: CandidateAddr,
    pub current_round_trip_time: Option<Duration>,
}
pub struct PeerStats {
    pub selected_candidate_pair: Option<CandidatePair>,
    pub rtt: Option<Duration>,
}

pub enum Event {
    Connected,
    IceConnectionStateChange(IceConnectionState),
    ChannelOpen(channel::ChannelId, String),
    ChannelClose(channel::ChannelId),
    ChannelData(ChannelData),
    PeerStats(PeerStats),
    Other,
}

pub enum Output {
    Timeout(Instant),
    Transmit(net::Transmit),
    Event(Event),
}

pub enum Input<'a> {
    Receive(Instant, net::Receive<'a>),
    Timeout(Instant),
}

pub struct Channel;
impl Channel {
    pub fn write(&mut self, _: bool, _: &[u8]) -> Result<bool, Error> {
        Err(Error)
    }
    pub fn buffered_amount(&self) -> usize {
        0
    }
}

pub struct RtcConfig;
impl RtcConfig {
    pub fn new() -> Self {
        RtcConfig
    }
    pub fn set_crypto_provider(self, _: Arc<crypto::CryptoProvider>) -> Self {
        self
    }
    pub fn set_stats_interval(self, _: Option<Duration>) -> Self {
        self
    }
    pub fn set_sctp_max_buffered_amount(self, _: usize) -> Self {
        self
    }
    pub fn build(self, _: Instant) -> Rtc {
        Rtc
    }
}

pub struct Rtc;
impl Rtc {
    pub fn add_local_candidate(&mut self, _: Candidate) -> Option<Candidate> {
        None
    }
    pub fn add_remote_candidate(&mut self, _: Candidate) {}
    pub fn sdp_api(&mut self) -> change::SdpApi {
        change::SdpApi
    }
    pub fn poll_output(&mut self) -> Result<Output, Error> {
        Err(Error)
    }
    pub fn handle_input(&mut self, _: Input<'_>) -> Result<(), Error> {
        Err(Error)
    }
    pub fn accepts(&self, _: &Input<'_>) -> bool {
        false
    }
    pub fn channel(&mut self, _: channel::ChannelId) -> Option<Channel> {
        None
    }
    pub fn is_alive(&self) -> bool {
        false
    }
    pub fn close(&mut self) -> Result<(), Error> {
        Err(Error)
    }
    pub fn disconnect(&mut self) {}
}
