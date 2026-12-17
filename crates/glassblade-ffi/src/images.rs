//! One-shot, bounded attachment uploads and image reads. Media sources and encryption keys stay in core.
use crate::{
    Bridge, Command, copy,
    events::{Event, Failure},
};
use std::{
    ffi::c_char,
    ptr,
    sync::{Arc, OnceLock},
};
use tokio::sync::{OwnedSemaphorePermit, oneshot, watch};
use twayblade_core::conversation::{AttachmentError, Conversation, ImageError, PreviewSize};

const MAX_ATTACHMENT: usize = 24 * 1024 * 1024;

pub struct Upload {
    pub epoch: u64,
    pub generation: u64,
    pub request: u64,
    filename: String,
    data: Vec<u8>,
    caption: String,
    _permit: OwnedSemaphorePermit,
}

impl Upload {
    pub async fn run(self, conversation: Conversation) -> Event {
        let outcome = async {
            let draft = conversation.prepare_bytes(self.filename, self.data).await?;
            let caption = (!self.caption.trim().is_empty()).then_some(self.caption);
            conversation
                .send_attachment_with_caption(draft, caption)
                .await
        }
        .await;
        let error = outcome.err().map(|e| match e {
            AttachmentError::Limit { .. } => Failure::AttachmentLimit,
            AttachmentError::File => Failure::InvalidFile,
            _ => Failure::AttachmentUpload,
        });
        Event::Result {
            epoch: self.epoch,
            request: self.request,
            error,
        }
    }
}

/// # Safety
/// Borrow valid UTF-8 C strings and a readable buffer of `len` bytes for this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_send_attachment(
    bridge: &Bridge,
    epoch: u64,
    generation: u64,
    request: u64,
    filename: *const c_char,
    caption: *const c_char,
    bytes: *const u8,
    len: usize,
) -> bool {
    if bytes.is_null() || !(1..=MAX_ATTACHMENT).contains(&len) {
        return false;
    }
    let Ok(permit) = bridge.upload.clone().try_acquire_owned() else {
        return false;
    };
    let Some(caption) = (unsafe { copy(caption, 65536) }) else {
        return false;
    };
    let Some(filename) = (unsafe { copy(filename, 1024) }) else {
        return false;
    };
    if filename.trim().is_empty() || filename.contains('/') {
        return false;
    }
    let data = unsafe { std::slice::from_raw_parts(bytes, len) };
    bridge
        .commands
        .try_send(Command::Upload(Upload {
            epoch,
            generation,
            request,
            filename,
            caption,
            data: data.to_vec(),
            _permit: permit,
        }))
        .is_ok()
}

type Pixels = Arc<Vec<u8>>;

pub struct Fetch {
    pub epoch: u64,
    pub generation: u64,
    id: String,
    large: bool,
    cancel: watch::Receiver<bool>,
    reply: oneshot::Sender<Result<Pixels, ImageError>>,
}

impl Fetch {
    pub async fn run(self, conversation: Conversation) {
        let result = if self.large {
            conversation
                .viewer_image(&self.id, self.cancel)
                .await
                .map(|image| image.clipboard_png)
        } else {
            conversation
                .attachment_preview(&self.id, PreviewSize::Default, true, self.cancel)
                .await
                .map(|preview| preview.png)
        };
        let _ = self.reply.send(result);
    }
}

pub struct Preview {
    cancel: watch::Sender<bool>,
    png: OnceLock<Pixels>,
}

#[repr(C)]
pub struct ImageData {
    bytes: *const u8,
    len: usize,
    status: u8,
}

impl ImageData {
    fn failed(status: u8) -> Self {
        Self {
            bytes: ptr::null(),
            len: 0,
            status,
        }
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_preview_new() -> *mut Preview {
    Box::into_raw(Box::new(Preview {
        cancel: watch::channel(false).0,
        png: OnceLock::new(),
    }))
}

/// # Safety
/// One background call per preview. Borrow a valid NUL-terminated UTF-8 ID.
/// The returned PNG is borrowed until gb_preview_free.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_preview_read(
    bridge: &Bridge,
    preview: &Preview,
    epoch: u64,
    generation: u64,
    id: *const c_char,
    large: bool,
) -> ImageData {
    let Some(id) = (unsafe { copy(id, 1024) }) else {
        return ImageData::failed(1);
    };
    let (reply, receive) = oneshot::channel();
    let fetch = Fetch {
        epoch,
        generation,
        id,
        large,
        cancel: preview.cancel.subscribe(),
        reply,
    };
    if *fetch.cancel.borrow() || bridge.commands.try_send(Command::Preview(fetch)).is_err() {
        return ImageData::failed(1);
    }
    match receive.blocking_recv() {
        Ok(Ok(data)) => {
            let png = preview.png.get_or_init(|| data);
            ImageData {
                bytes: png.as_ptr(),
                len: png.len(),
                status: 0,
            }
        }
        Ok(Err(ImageError::Limit)) => ImageData::failed(2),
        Ok(Err(ImageError::Corrupt)) => ImageData::failed(3),
        _ => ImageData::failed(1),
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn gb_preview_cancel(preview: &Preview) {
    preview.cancel.send_replace(true);
}

/// # Safety
/// Free exactly once after the read and all cancellation calls have returned.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn gb_preview_free(preview: *mut Preview) {
    if !preview.is_null() {
        drop(unsafe { Box::from_raw(preview) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn cancelled_request_does_not_enqueue_media() {
        let bridge = crate::gb_open(255); // Never select an installed profile.
        assert!(!bridge.is_null());
        let request = gb_preview_new();
        // SAFETY: Valid handles and static buffers, freed once below.
        unsafe {
            gb_preview_cancel(&*request);
            let result = gb_preview_read(&*bridge, &*request, 1, 2, c"item".as_ptr(), false);
            assert!(result.bytes.is_null() && result.len == 0 && result.status != 0);
            let data = [0u8; 8];
            for (name, len) in [(c"/tmp/test", 8), (c"", 8), (c"empty.txt", 0)] {
                assert!(!gb_send_attachment(
                    &*bridge,
                    1,
                    2,
                    3,
                    name.as_ptr(),
                    c"".as_ptr(),
                    data.as_ptr(),
                    len
                ));
            }
            gb_preview_free(request);
            crate::gb_free(bridge);
        }
    }
}
