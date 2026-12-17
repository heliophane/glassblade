#![recursion_limit = "512"]
//! Glassblade's C boundary. The header in macos/Sources/CGlassblade defines ownership.
mod engine;
mod events;
mod images;

use engine::{Command, Engine, Selection};
use events::Event;
use std::{
    ffi::{CStr, CString, c_char},
    ptr,
    sync::{Arc, Mutex},
};
use tokio::{
    runtime::{Builder, Runtime},
    sync::{mpsc, watch},
};
use twayblade_core::auth::BrowserMethod;
use zeroize::Zeroizing;

struct Updates {
    ordered: mpsc::Receiver<Event>,
    rooms: watch::Receiver<Option<Arc<Event>>>,
    timeline: watch::Receiver<Option<Arc<Event>>>,
}

impl Updates {
    async fn next(&mut self) -> Option<Arc<Event>> {
        loop {
            // Deliver account transitions before any data from that account.
            tokio::select! {
                biased;
                result = self.ordered.recv() => return result.map(Arc::new),
                Ok(()) = self.rooms.changed() => {
                    if let Some(event) = self.rooms.borrow_and_update().clone() { return Some(event); }
                }
                Ok(()) = self.timeline.changed() => {
                    if let Some(event) = self.timeline.borrow_and_update().clone() { return Some(event); }
                }
            }
        }
    }
}

pub struct Bridge {
    runtime: Runtime,
    upload: Arc<tokio::sync::Semaphore>,
    stop: watch::Sender<bool>,
    commands: mpsc::Sender<Command>,
    selection: watch::Sender<Selection>,
    updates: Mutex<Updates>,
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_open(fixture: u8) -> *mut Bridge {
    let Ok(runtime) = Builder::new_multi_thread()
        .worker_threads(2)
        .thread_stack_size(8 * 1024 * 1024)
        .enable_all()
        .build()
    else {
        return ptr::null_mut();
    };
    let (commands, receiver) = mpsc::channel(16);
    let (selection, selected) = watch::channel(Selection::default());
    let (stop, mut stopped) = watch::channel(false);
    let (ordered, replies) = mpsc::channel(16);
    let (rooms, room_updates) = watch::channel(None);
    let (timeline, timeline_updates) = watch::channel(None);
    let engine = Engine {
        commands: receiver,
        selection: selected,
        ordered,
        rooms,
        timeline,
    };
    runtime.spawn(async move {
        tokio::select! {
            biased;
            _ = stopped.changed() => (),
            _ = engine.run(fixture) => (),
        }
    });
    Box::into_raw(Box::new(Bridge {
        runtime,
        upload: Arc::new(tokio::sync::Semaphore::new(1)),
        stop,
        commands,
        selection,
        updates: Mutex::new(Updates {
            ordered: replies,
            rooms: room_updates,
            timeline: timeline_updates,
        }),
    }))
}

unsafe fn copy(input: *const c_char, limit: usize) -> Option<String> {
    if input.is_null() {
        return None;
    }
    // SAFETY: caller lends a NUL-terminated string for the duration of the call.
    let bytes = unsafe { CStr::from_ptr(input) }.to_bytes();
    if bytes.len() > limit {
        return None;
    }
    std::str::from_utf8(bytes).ok().map(str::to_owned)
}

/// # Safety
/// The server must be a borrowed NUL-terminated UTF-8 string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_discover(bridge: &Bridge, server: *const c_char) -> bool {
    unsafe { copy(server, 2048) }
        .is_some_and(|s| bridge.commands.try_send(Command::Discover(s)).is_ok())
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_sso(bridge: &Bridge) -> bool {
    bridge
        .commands
        .try_send(Command::Browser(BrowserMethod::Sso))
        .is_ok()
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_oauth(bridge: &Bridge) -> bool {
    bridge
        .commands
        .try_send(Command::Browser(BrowserMethod::OAuth))
        .is_ok()
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_cancel_browser(bridge: &Bridge) -> bool {
    bridge.commands.try_send(Command::CancelBrowser).is_ok()
}

/// # Safety
/// Both strings must remain valid and NUL-terminated during the call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_login(
    bridge: &Bridge,
    user: *const c_char,
    password: *const c_char,
) -> bool {
    let Some(user) = (unsafe { copy(user, 1024) }) else {
        return false;
    };
    let Some(password) = (unsafe { copy(password, 16384) }) else {
        return false;
    };
    bridge
        .commands
        .try_send(Command::Login(user, Zeroizing::new(password)))
        .is_ok()
}

/// # Safety
/// Room must be a borrowed NUL-terminated UTF-8 string. Empty deselects.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_select(
    bridge: &Bridge,
    epoch: u64,
    generation: u64,
    room: *const c_char,
) -> bool {
    let Some(room) = (unsafe { copy(room, 1024) }) else {
        return false;
    };
    if bridge.selection.is_closed() {
        return false;
    }
    bridge.selection.send_if_modified(|latest| {
        if (epoch, generation) <= (latest.epoch, latest.generation) {
            return false;
        }
        *latest = Selection {
            epoch,
            generation,
            room,
        };
        true
    })
}

/// # Safety
/// Body must be a borrowed NUL-terminated UTF-8 string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_send(
    bridge: &Bridge,
    epoch: u64,
    generation: u64,
    request: u64,
    body: *const c_char,
) -> bool {
    let Some(text) = (unsafe { copy(body, 65536) }) else {
        return false;
    };
    bridge
        .commands
        .try_send(Command::Send {
            epoch,
            generation,
            request,
            text,
        })
        .is_ok()
}

/// # Safety
/// Room must be a borrowed NUL-terminated UTF-8 string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_favorite(
    bridge: &Bridge,
    epoch: u64,
    request: u64,
    room: *const c_char,
    value: bool,
) -> bool {
    let Some(room) = (unsafe { copy(room, 1024) }) else {
        return false;
    };
    bridge
        .commands
        .try_send(Command::Favorite {
            epoch,
            request,
            room,
            value,
        })
        .is_ok()
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_logout(bridge: &Bridge, epoch: u64) -> bool {
    bridge.commands.try_send(Command::Logout(epoch)).is_ok()
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_next(bridge: &Bridge) -> *mut c_char {
    let Ok(mut updates) = bridge.updates.try_lock() else {
        return ptr::null_mut();
    };
    let Some(event) = bridge.runtime.block_on(updates.next()) else {
        return ptr::null_mut();
    };
    serde_json::to_vec(event.as_ref())
        .ok()
        .and_then(|bytes| CString::new(bytes).ok())
        .map_or(ptr::null_mut(), CString::into_raw)
}

/// # Safety
/// Only pass an unmodified string returned by gb_next, exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_string_free(value: *mut c_char) {
    if !value.is_null() {
        drop(unsafe { CString::from_raw(value) });
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_stop(bridge: &Bridge) {
    bridge.stop.send_replace(true);
}

/// # Safety
/// Pass the pointer returned by gb_open once, after all concurrent calls finish.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_free(bridge: *mut Bridge) {
    if !bridge.is_null() {
        let bridge = unsafe { Box::from_raw(bridge) };
        gb_stop(&bridge);
        bridge
            .runtime
            .shutdown_timeout(std::time::Duration::from_secs(3));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[tokio::test]
    async fn transitions_precede_only_the_latest_replacement() {
        let (ordered, replies) = mpsc::channel(2);
        let (rooms, room_updates) = watch::channel(None);
        let (_timeline, timeline_updates) = watch::channel(None);
        let mut updates = Updates {
            ordered: replies,
            rooms: room_updates,
            timeline: timeline_updates,
        };
        for epoch in 1..=5 {
            rooms.send_replace(Some(Arc::new(Event::Rooms {
                epoch,
                status: "connected",
                rooms: vec![],
                limited: false,
            })));
        }
        ordered.send(Event::SignedOut).await.unwrap();
        ordered
            .send(Event::SignedIn {
                epoch: 5,
                user: String::new(),
            })
            .await
            .unwrap();
        assert!(matches!(
            updates.next().await.as_deref(),
            Some(Event::SignedOut)
        ));
        assert!(matches!(
            updates.next().await.as_deref(),
            Some(Event::SignedIn { epoch: 5, .. })
        ));
        assert!(matches!(
            updates.next().await.as_deref(),
            Some(Event::Rooms { epoch: 5, .. })
        ));
        drop(ordered);
        assert!(updates.next().await.is_none());
    }

    #[test]
    fn rejects_invalid_command_strings() {
        // SAFETY: Static NUL-terminated test buffers, or a deliberately null input.
        unsafe {
            assert!(copy(ptr::null(), 8).is_none());
            assert!(copy(c"too long".as_ptr(), 1).is_none());
            assert!(copy(c"\xff".as_ptr(), 8).is_none());
            assert!(copy(c"🚀".as_ptr(), 4).is_some());
        }
    }
}
