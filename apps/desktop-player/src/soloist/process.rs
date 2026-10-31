//! `soloist.exe` as a child of the player. It runs inside a Job object that kills it when the
//! player goes away, even on a crash, so a stale Soloist never holds the data dir (a second one
//! would exit with code 1, "another instance already using the data directory").

use super::daemon::{self, ADDR_FILE, Exit, PORT_FILE};
use super::socket::WsSocket;
use super::{Launcher, Running, Socket};
use std::os::windows::io::AsRawHandle;
use std::os::windows::process::CommandExt;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::sync::OnceLock;
use windows::Win32::Foundation::HANDLE;
use windows::Win32::System::JobObjects::{
    AssignProcessToJobObject, CreateJobObjectW, JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE,
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION, JobObjectExtendedLimitInformation,
    SetInformationJobObject,
};

const CREATE_NO_WINDOW: u32 = 0x0800_0000;
/// The name the streamer picks in Spotify's device list.
pub const DEVICE_NAME: &str = "Premiere Ecoute";

/// Where Soloist lives: `%LOCALAPPDATA%\premiere-ecoute-player\soloist\`.
pub fn home() -> Option<PathBuf> {
    std::env::var_os("LOCALAPPDATA").map(|d| {
        PathBuf::from(d)
            .join("premiere-ecoute-player")
            .join("soloist")
    })
}

/// The job every Soloist runs in, for the whole life of the player. Its handle is never closed:
/// Windows closes it when the player exits, which kills Soloist.
fn job() -> Result<HANDLE, String> {
    static JOB: OnceLock<Result<isize, String>> = OnceLock::new();
    JOB.get_or_init(|| {
        // SAFETY: plain Win32 calls; `info` lives across the call that reads it.
        unsafe {
            let job = CreateJobObjectW(None, None).map_err(|e| e.message())?;
            let mut info = JOBOBJECT_EXTENDED_LIMIT_INFORMATION::default();
            info.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            SetInformationJobObject(
                job,
                JobObjectExtendedLimitInformation,
                &info as *const _ as *const _,
                std::mem::size_of::<JOBOBJECT_EXTENDED_LIMIT_INFORMATION>() as u32,
            )
            .map_err(|e| e.message())?;
            Ok(job.0 as isize)
        }
    })
    .clone()
    .map(|h| HANDLE(h as *mut _))
}

pub struct ProcessLauncher {
    exe: PathBuf,
    data_dir: PathBuf,
    log: PathBuf,
    api_key: String,
}

impl ProcessLauncher {
    pub fn new(home: &Path, api_key: String) -> Self {
        Self {
            exe: home.join("soloist.exe"),
            data_dir: home.join("data"),
            log: home.join(daemon::LOG_FILE),
            api_key,
        }
    }
}

impl Launcher for ProcessLauncher {
    fn launch(&mut self) -> Result<Box<dyn Running>, String> {
        if !self.exe.is_file() {
            return Err("soloist.exe not found. Put it in the Soloist folder".into());
        }
        std::fs::create_dir_all(&self.data_dir).map_err(|e| e.to_string())?;
        // Left behind by a Soloist that did not shut down: they would point at a dead port.
        let _ = std::fs::remove_file(self.data_dir.join(ADDR_FILE));
        let _ = std::fs::remove_file(self.data_dir.join(PORT_FILE));
        let log = std::fs::File::create(&self.log).map_err(|e| e.to_string())?;
        let child = Command::new(&self.exe)
            .args(daemon::args(DEVICE_NAME, &self.api_key, &self.data_dir))
            .stdin(Stdio::null())
            .stdout(log.try_clone().map_err(|e| e.to_string())?)
            .stderr(log)
            .creation_flags(CREATE_NO_WINDOW)
            .spawn()
            .map_err(|e| e.to_string())?;
        let process = Process {
            child,
            data_dir: self.data_dir.clone(),
        };
        // SAFETY: the child's handle is valid while `process.child` lives.
        unsafe {
            AssignProcessToJobObject(job()?, HANDLE(process.child.as_raw_handle()))
                .map_err(|e| e.message())?;
        }
        Ok(Box::new(process))
    }
}

struct Process {
    child: Child,
    data_dir: PathBuf,
}

impl Running for Process {
    fn exit(&mut self) -> Option<Exit> {
        match self.child.try_wait() {
            Ok(Some(status)) => Some(Exit::from_code(status.code())),
            Ok(None) => None,
            Err(_) => Some(Exit::Stopped(None)),
        }
    }

    fn connect(&mut self) -> Result<Option<Box<dyn Socket>>, String> {
        let read = |name| std::fs::read_to_string(self.data_dir.join(name)).ok();
        let (Some(addr), Some(port)) = (read(ADDR_FILE), read(PORT_FILE)) else {
            return Ok(None);
        };
        let url = daemon::endpoint(&addr, &port)?;
        Ok(Some(Box::new(WsSocket::connect(&url)?)))
    }
}

impl Drop for Process {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
    }
}
