//! The WebSocket to Soloist on this machine: plain `ws://` on a loopback address (checked by
//! `daemon::endpoint`), JSON text frames.

use super::Socket;
use std::io::ErrorKind;
use std::net::{SocketAddr, TcpStream};
use std::time::Duration;
use tungstenite::protocol::WebSocketConfig;
use tungstenite::{Error as WsError, Message, WebSocket};

const CONNECT_TIMEOUT: Duration = Duration::from_secs(2);
const WRITE_TIMEOUT: Duration = Duration::from_secs(2);
/// `playback_state` and `queue_changed` carry several entities with their covers.
const MAX_MESSAGE: usize = 1024 * 1024;

pub struct WsSocket {
    socket: WebSocket<TcpStream>,
}

impl WsSocket {
    /// `url` is `ws://<loopback>:<port>`, from `daemon::endpoint`.
    pub fn connect(url: &str) -> Result<Self, String> {
        let addr: SocketAddr = url
            .strip_prefix("ws://")
            .ok_or("not a ws:// address")?
            .parse()
            .map_err(|e| format!("bad Soloist address: {e}"))?;
        let stream =
            TcpStream::connect_timeout(&addr, CONNECT_TIMEOUT).map_err(|e| e.to_string())?;
        let _ = stream.set_nodelay(true);
        let _ = stream.set_write_timeout(Some(WRITE_TIMEOUT));
        let _ = stream.set_read_timeout(Some(CONNECT_TIMEOUT));
        let config = WebSocketConfig::default()
            .max_message_size(Some(MAX_MESSAGE))
            .max_frame_size(Some(MAX_MESSAGE));
        let (socket, _) = tungstenite::client::client_with_config(url, stream, Some(config))
            .map_err(|e| format!("Soloist refused the WebSocket: {e}"))?;
        Ok(Self { socket })
    }
}

fn timed_out(e: &WsError) -> bool {
    matches!(e, WsError::Io(io) if matches!(io.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut))
}

impl Socket for WsSocket {
    fn send(&mut self, text: &str) -> Result<(), String> {
        self.socket
            .send(Message::text(text))
            .map_err(|e| e.to_string())
    }

    fn recv(&mut self, wait: Duration) -> Result<Option<String>, String> {
        // A zero read timeout is refused by the OS: the shortest wait is a millisecond.
        let _ = self
            .socket
            .get_mut()
            .set_read_timeout(Some(wait.max(Duration::from_millis(1))));
        loop {
            match self.socket.read() {
                Ok(Message::Text(text)) => return Ok(Some(text.to_string())),
                Ok(Message::Close(_)) => return Err("Soloist closed the WebSocket".into()),
                // Pings are answered by tungstenite; binary frames are not part of the API.
                Ok(_) => continue,
                Err(e) if timed_out(&e) => {
                    // A pong may be waiting to go out.
                    let _ = self.socket.flush();
                    return Ok(None);
                }
                Err(e) => return Err(e.to_string()),
            }
        }
    }
}
