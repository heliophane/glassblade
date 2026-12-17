//! Only complete, replaceable lists and timelines cross the latest-value channels.
use serde::Serialize;
use twayblade_core::{
    activity::PreviewBody,
    auth::{Account, AuthError},
    channels::ChannelKind,
    conversation::{ConversationSnapshot, DeliveryState, MessageKind, TimelineStatus},
    rooms::{RoomSnapshot, SyncStatus},
};

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub enum Failure {
    Storage,
    Locked,
    Denied,
    Restore,
    Discovery,
    Unsupported,
    Browser,
    Cancelled,
    Timeout,
    Login,
    Logout,
    Revoked,
    Queue,
    AttachmentLimit,
    AttachmentUpload,
    InvalidFile,
    Favorite,
    Stale,
}

impl From<AuthError> for Failure {
    fn from(error: AuthError) -> Self {
        match error {
            AuthError::AlreadyRunning => Self::Locked,
            AuthError::CredentialDenied => Self::Denied,
            AuthError::Storage => Self::Storage,
            AuthError::Restore => Self::Restore,
            AuthError::Timeout => Self::Timeout,
            AuthError::Cancelled => Self::Cancelled,
            AuthError::Callback | AuthError::OAuth => Self::Browser,
            AuthError::Logout => Self::Logout,
            _ => Self::Login,
        }
    }
}

#[derive(Serialize)]
#[serde(tag = "kind", rename_all = "camelCase")]
pub enum Event {
    SignedOut,
    Error {
        error: Failure,
    },
    Server {
        server: LoginOptions,
    },
    OpenBrowser {
        url: String,
    },
    SignedIn {
        epoch: u64,
        user: String,
    },
    Rooms {
        epoch: u64,
        status: &'static str,
        rooms: Vec<Room>,
        limited: bool,
    },
    Timeline {
        epoch: u64,
        generation: u64,
        room: String,
        status: &'static str,
        messages: Vec<Message>,
        members: Vec<Person>,
        limited: bool,
    },
    Result {
        epoch: u64,
        request: u64,
        error: Option<Failure>,
    },
}

#[derive(Clone, Serialize)]
pub struct LoginOptions {
    pub homeserver: String,
    pub password: bool,
    pub sso: bool,
    pub oauth: bool,
}

#[derive(Serialize)]
pub struct Room {
    id: String,
    name: String,
    topic: String,
    direct: bool,
    favorite: bool,
    unread: u64,
    encrypted: bool,
    preview: Option<Preview>,
}

#[derive(Serialize)]
struct Preview {
    kind: &'static str,
    author: String,
    mine: bool,
    text: String,
    date: u64,
}

#[derive(Serialize)]
pub struct Person {
    id: String,
    name: String,
}

#[derive(Serialize)]
pub struct Message {
    id: String,
    author: Person,
    date: i64,
    text: String,
    mine: bool,
    content: &'static str,
    filename: Option<String>,
    delivery: &'static str,
}

fn bounded(mut value: String, limit: usize) -> String {
    if value.len() > limit {
        value.truncate(value.floor_char_boundary(limit));
        value.push('…');
    }
    value
}

impl Event {
    pub async fn rooms(account: &Account, epoch: u64, snapshot: RoomSnapshot) -> Self {
        let status = match snapshot.status {
            SyncStatus::Connecting => "connecting",
            SyncStatus::Syncing => "syncing",
            SyncStatus::Connected => "connected",
            SyncStatus::Offline => "offline",
            SyncStatus::Failed => "failed",
            SyncStatus::Stopped => "stopped",
        };
        let mut visible = snapshot
            .rooms
            .into_iter()
            .filter(|r| !r.is_space && r.channel_kind == ChannelKind::Text);
        let mut rooms: Vec<_> = visible
            .by_ref()
            .take(2048)
            .map(|r| Room {
                id: r.id,
                name: bounded(r.name, 512),
                topic: bounded(r.topic.unwrap_or_default(), 1024),
                direct: r.direct,
                favorite: r.favourite,
                unread: r.unread,
                encrypted: r.encrypted,
                preview: None,
            })
            .collect();
        // Starting SDK latest-event tracking for every room at launch is expensive.
        // Limit it to the leading page and let a slow cache miss fall back to the topic.
        let ids: Vec<_> = rooms.iter().take(32).map(|r| r.id.clone()).collect();
        if !ids.is_empty()
            && let Ok(previews) = tokio::time::timeout(
                std::time::Duration::from_millis(250),
                account.room_previews(&ids),
            )
            .await
        {
            for preview in previews {
                let (kind, text) = match preview.body {
                    PreviewBody::Text(text) => ("text", text),
                    PreviewBody::Image => ("image", String::new()),
                    PreviewBody::Sticker => ("sticker", String::new()),
                    PreviewBody::File(name) => ("file", name),
                    _ => continue,
                };
                if let Some(room) = rooms.iter_mut().take(32).find(|r| r.id == preview.room) {
                    room.preview = Some(Preview {
                        kind,
                        author: bounded(preview.sender_name, 512),
                        mine: preview.own,
                        text,
                        date: preview.timestamp_ms,
                    });
                }
            }
        }
        Self::Rooms {
            epoch,
            status,
            rooms,
            limited: visible.next().is_some(),
        }
    }

    pub fn timeline(epoch: u64, snapshot: ConversationSnapshot, user: &str) -> Self {
        let status = match snapshot.status {
            TimelineStatus::Loading => "loading",
            TimelineStatus::Retrying => "retrying",
            TimelineStatus::Ready | TimelineStatus::HistoryFailed => "ready",
            TimelineStatus::Unavailable => "unavailable",
            TimelineStatus::Failed => "failed",
        };
        let skip = snapshot.messages.len().saturating_sub(300);
        let messages = snapshot
            .messages
            .into_iter()
            .skip(skip)
            .map(|m| Message {
                id: m.id,
                mine: m.sender == user,
                author: Person {
                    id: m.sender,
                    name: bounded(m.display_name, 512),
                },
                date: m.timestamp_ms,
                text: bounded(m.body, 16384),
                filename: m.attachment.map(|a| {
                    bounded(
                        twayblade_core::conversation::sanitize_filename(&a.filename),
                        180,
                    )
                }),
                content: match m.kind {
                    MessageKind::Image => "image",
                    MessageKind::Sticker => "sticker",
                    MessageKind::Text | MessageKind::Emote | MessageKind::Notice => "text",
                    MessageKind::Redacted => "redacted",
                    MessageKind::Undecryptable => "undecryptable",
                    MessageKind::Membership => "membership",
                    MessageKind::Poll => "poll",
                    MessageKind::Voice | MessageKind::File => "attachment",
                },
                delivery: match m.delivery {
                    DeliveryState::Queued => "queued",
                    DeliveryState::Failed => "failed",
                    DeliveryState::Remote | DeliveryState::Sent => "sent",
                },
            })
            .collect();
        let members = snapshot
            .members
            .into_iter()
            .take(256)
            .map(|m| Person {
                id: m.user_id,
                name: bounded(m.display_name, 512),
            })
            .collect();
        Self::Timeline {
            epoch,
            generation: snapshot.generation,
            room: snapshot.room_id,
            status,
            messages,
            members,
            limited: skip > 0,
        }
    }
}
