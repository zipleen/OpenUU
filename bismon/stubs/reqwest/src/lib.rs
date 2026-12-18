//! Offline stand-in for reqwest 0.12. `Client::builder().build()` always fails, so no `Client` exists and
//! no request can be made. Nothing here opens a socket.
use std::fmt;
use std::time::Duration;

#[derive(Debug)]
pub struct Error;
impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("internet access is not part of this build")
    }
}
impl std::error::Error for Error {}

#[derive(Clone)]
enum Never {}

pub struct ClientBuilder;
impl ClientBuilder {
    pub fn pool_idle_timeout(self, _: Duration) -> Self {
        self
    }
    pub fn pool_max_idle_per_host(self, _: usize) -> Self {
        self
    }
    pub fn https_only(self, _: bool) -> Self {
        self
    }
    pub fn timeout(self, _: Duration) -> Self {
        self
    }
    pub fn connect_timeout(self, _: Duration) -> Self {
        self
    }
    pub fn danger_accept_invalid_certs(self, _: bool) -> Self {
        self
    }
    pub fn redirect(self, _: redirect::Policy) -> Self {
        self
    }
    pub fn build(self) -> Result<Client, Error> {
        Err(Error)
    }
}

/// Can not be made: `ClientBuilder::build` fails.
#[derive(Clone)]
pub struct Client(Never);
impl Client {
    pub fn builder() -> ClientBuilder {
        ClientBuilder
    }
    pub fn get(&self, _: &str) -> RequestBuilder {
        match self.0 {}
    }
    pub fn post(&self, _: &str) -> RequestBuilder {
        match self.0 {}
    }
}

pub struct RequestBuilder(Never);
impl RequestBuilder {
    pub fn timeout(self, _: Duration) -> Self {
        self
    }
    pub fn header(self, _: impl AsRef<str>, _: impl AsRef<str>) -> Self {
        self
    }
    pub fn json<T>(self, _: &T) -> Self {
        self
    }
    pub async fn send(self) -> Result<Response, Error> {
        match self.0 {}
    }
}

pub struct Response(Never);
impl Response {
    pub fn status(&self) -> StatusCode {
        match self.0 {}
    }
    pub fn headers(&self) -> &header::HeaderMap {
        match self.0 {}
    }
    pub fn error_for_status(self) -> Result<Self, Error> {
        Err(Error)
    }
    pub async fn text(self) -> Result<String, Error> {
        match self.0 {}
    }
    pub async fn json<T>(self) -> Result<T, Error> {
        match self.0 {}
    }
}

pub struct StatusCode(Never);
impl StatusCode {
    pub fn is_success(&self) -> bool {
        match self.0 {}
    }
    pub fn as_u16(&self) -> u16 {
        match self.0 {}
    }
}
impl fmt::Display for StatusCode {
    fn fmt(&self, _: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self.0 {}
    }
}

pub mod redirect {
    pub struct Policy;
    impl Policy {
        pub fn none() -> Self {
            Policy
        }
    }
}

pub mod header {
    pub const ACCEPT: &str = "accept";
    pub struct HeaderMap;
    pub struct HeaderValue;
    impl HeaderValue {
        pub fn to_str(&self) -> Result<&str, super::Error> {
            Err(super::Error)
        }
    }
    impl HeaderMap {
        pub fn new() -> Self {
            HeaderMap
        }
        pub fn contains_key(&self, _: &str) -> bool {
            false
        }
        pub fn get(&self, _: &str) -> Option<&HeaderValue> {
            None
        }
    }
}
