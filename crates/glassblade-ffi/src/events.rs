//! Only complete, replaceable lists and timelines cross the latest-value channels.
use serde::{Serialize, Serializer};
use twayblade_core::{
    activity::PreviewBody,
    auth::{Account, AuthError},
    channels::ChannelKind,
    conversation::{ConversationSnapshot, DeliveryState, MessageKind, TimelineStatus},
    rooms::{RoomSnapshot, SyncStatus},
    security::{SecurityError, SecuritySnapshot, VerificationPhase},
};
use zeroize::Zeroizing;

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
    SecurityUnavailable,
    SecuritySetup,
    SecurityRecovery,
    SecurityVerification,
    SecurityNoSignedSession,
}

impl From<SecurityError> for Failure {
    fn from(error: SecurityError) -> Self {
        match error {
            SecurityError::Unavailable | SecurityError::DeviceAuthentication => {
                Self::SecurityUnavailable
            }
            SecurityError::Setup => Self::SecuritySetup,
            SecurityError::Recovery => Self::SecurityRecovery,
            SecurityError::Verification => Self::SecurityVerification,
            SecurityError::NoSignedSession => Self::SecurityNoSignedSession,
        }
    }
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
    Security {
        epoch: u64,
        #[serde(flatten)]
        state: SecurityState,
    },
    RecoveryKey {
        epoch: u64,
        request: u64,
        #[serde(serialize_with = "serialize_secret")]
        key: Zeroizing<String>,
    },
    Result {
        epoch: u64,
        request: u64,
        error: Option<Failure>,
    },
}

fn serialize_secret<S: Serializer>(
    value: &Zeroizing<String>,
    serializer: S,
) -> Result<S::Ok, S::Error> {
    serializer.serialize_str(value.as_str())
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SecurityDevice {
    pub id: String,
    pub name: Option<String>,
    pub verified: bool,
    pub signed: bool,
    pub current: bool,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct VerificationEmoji {
    pub symbol: String,
    pub description: String,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SecurityVerification {
    pub flow: String,
    pub other_user: String,
    pub is_self: bool,
    pub incoming: bool,
    pub phase: &'static str,
    pub emojis: Vec<VerificationEmoji>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SecurityState {
    pub ready: bool,
    pub failed: bool,
    pub has_identity: bool,
    pub verified: bool,
    pub backup_exists: bool,
    pub recovery_enabled: bool,
    pub devices: Vec<SecurityDevice>,
    pub limited: bool,
    pub verification: Option<SecurityVerification>,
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

    pub fn security(epoch: u64, snapshot: SecuritySnapshot, user: &str) -> Self {
        let limited = snapshot.devices.len() > 128;
        let devices = snapshot
            .devices
            .into_iter()
            .take(128)
            .map(|device| SecurityDevice {
                id: bounded(device.id, 256),
                name: device.name.map(|name| bounded(name, 256)),
                verified: device.verified,
                signed: device.signed,
                current: device.current,
            })
            .collect();
        let verification = snapshot.verification.map(|view| {
            let (phase, emojis) = match view.phase {
                VerificationPhase::Requested => ("requested", Vec::new()),
                VerificationPhase::Waiting => ("waiting", Vec::new()),
                VerificationPhase::Emojis(list) => (
                    "emojis",
                    list.into_iter()
                        .take(16)
                        .map(|(symbol, description)| VerificationEmoji {
                            symbol: bounded(symbol, 32),
                            description: bounded(description, 64),
                        })
                        .collect(),
                ),
                VerificationPhase::Confirmed => ("confirmed", Vec::new()),
                VerificationPhase::Done => ("done", Vec::new()),
                VerificationPhase::Cancelled => ("cancelled", Vec::new()),
            };
            SecurityVerification {
                flow: bounded(view.flow, 256),
                is_self: view.device == user,
                other_user: bounded(view.device, 512),
                incoming: view.incoming,
                phase,
                emojis,
            }
        });
        Self::Security {
            epoch,
            state: SecurityState {
                ready: snapshot.ready,
                failed: snapshot.failed,
                has_identity: snapshot.has_identity,
                verified: snapshot.verified,
                backup_exists: snapshot.backup_exists,
                recovery_enabled: snapshot.recovery_enabled,
                devices,
                limited,
                verification,
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use twayblade_core::security::{DeviceRow, VerificationView};

    #[test]
    fn maps_security_errors_to_distinct_failures() {
        assert!(matches!(
            Failure::from(SecurityError::Unavailable),
            Failure::SecurityUnavailable
        ));
        assert!(matches!(
            Failure::from(SecurityError::DeviceAuthentication),
            Failure::SecurityUnavailable
        ));
        assert!(matches!(
            Failure::from(SecurityError::Setup),
            Failure::SecuritySetup
        ));
        assert!(matches!(
            Failure::from(SecurityError::Recovery),
            Failure::SecurityRecovery
        ));
        assert!(matches!(
            Failure::from(SecurityError::Verification),
            Failure::SecurityVerification
        ));
        assert!(matches!(
            Failure::from(SecurityError::NoSignedSession),
            Failure::SecurityNoSignedSession
        ));
    }

    #[test]
    fn projects_security_snapshot_in_camel_case_with_bounded_devices_and_emojis() {
        let mut devices = Vec::new();
        for index in 0..130 {
            devices.push(DeviceRow {
                id: format!("DEV{index}"),
                name: Some(format!("Device {index}")),
                verified: index == 0,
                signed: true,
                current: index == 0,
            });
        }
        let snapshot = SecuritySnapshot {
            ready: true,
            failed: false,
            has_identity: true,
            verified: false,
            backup_exists: true,
            recovery_enabled: false,
            devices,
            verification: Some(VerificationView {
                flow: "flow-1".into(),
                device: "@alice:example.org".into(),
                incoming: true,
                phase: VerificationPhase::Emojis(vec![
                    ("🚀".into(), "Rocket".into()),
                    ("🐱".into(), "Cat".into()),
                ]),
            }),
            ..Default::default()
        };

        let event = Event::security(4, snapshot, "@alice:example.org");
        let value = serde_json::to_value(&event).unwrap();
        assert_eq!(value["kind"], "security");
        assert_eq!(value["epoch"], 4);
        assert_eq!(value["ready"], true);
        assert_eq!(value["hasIdentity"], true);
        assert_eq!(value["backupExists"], true);
        assert_eq!(value["recoveryEnabled"], false);
        assert_eq!(value["limited"], true);
        assert_eq!(value["devices"].as_array().unwrap().len(), 128);
        assert_eq!(value["verification"]["isSelf"], true);
        assert_eq!(value["verification"]["otherUser"], "@alice:example.org");
        assert_eq!(value["verification"]["incoming"], true);
        assert_eq!(value["verification"]["phase"], "emojis");
        assert_eq!(value["verification"]["emojis"][0]["symbol"], "🚀");
        assert_eq!(value["verification"]["emojis"][0]["description"], "Rocket");
    }

    #[test]
    fn serializes_recovery_key_event_without_exposing_zeroize_internals() {
        let event = Event::RecoveryKey {
            epoch: 2,
            request: 9,
            key: Zeroizing::new("EsTc example recovery key".into()),
        };
        let value = serde_json::to_value(&event).unwrap();
        assert_eq!(value["kind"], "recoveryKey");
        assert_eq!(value["epoch"], 2);
        assert_eq!(value["request"], 9);
        assert_eq!(value["key"], "EsTc example recovery key");
    }
}
