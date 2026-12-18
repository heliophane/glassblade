use crate::events::{Event, Failure, LoginOptions};
use futures_util::{StreamExt, stream::BoxStream};
use std::{future::Future, pin::Pin, sync::Arc};
use tokio::sync::{mpsc, watch};
use twayblade_core::{
    auth::{Account, BrowserMethod, Profile, SessionState},
    conversation::{Conversation, ConversationSnapshot},
    security::Security,
};
use zeroize::Zeroizing;

pub enum SecurityCommand {
    Refresh,
    VerifySelf,
    VerifyDevice(String),
    Accept,
    Confirm,
    Cancel(bool),
    Recover(Zeroizing<String>),
    SetupBackup,
}

pub enum Command {
    Discover(String),
    Browser(BrowserMethod),
    CancelBrowser,
    Preview(crate::images::Fetch),
    Upload(crate::images::Upload),
    Login(String, Zeroizing<String>),
    Send {
        epoch: u64,
        generation: u64,
        request: u64,
        text: String,
    },
    Favorite {
        epoch: u64,
        request: u64,
        room: String,
        value: bool,
    },
    Security {
        epoch: u64,
        request: u64,
        action: SecurityCommand,
    },
    Logout(u64),
}

#[derive(Clone, Default)]
pub struct Selection {
    pub epoch: u64,
    pub generation: u64,
    pub room: String,
}

pub struct Engine {
    pub commands: mpsc::Receiver<Command>,
    pub selection: watch::Receiver<Selection>,
    pub ordered: mpsc::Sender<Event>,
    pub rooms: watch::Sender<Option<Arc<Event>>>,
    pub timeline: watch::Sender<Option<Arc<Event>>>,
    pub security: watch::Sender<Option<Arc<Event>>>,
}

fn profile(fixture: u8) -> Result<Profile, Failure> {
    if fixture != 0 {
        #[cfg(feature = "local-fixture")]
        return Profile::fixture(
            std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
                .join("../../test-data/local")
                .as_path(),
            fixture,
        )
        .map_err(Into::into);
        #[cfg(not(feature = "local-fixture"))]
        return Err(Failure::Storage);
    }
    Profile::glassblade().map_err(Into::into)
}

impl LoginOptions {
    fn from_discovery(discovery: twayblade_core::LoginDiscovery) -> Result<Self, Failure> {
        let password = discovery
            .legacy_flows
            .is_some_and(|flows| flows.iter().any(|f| f == "m.login.password"));
        if !password && !discovery.sso && !discovery.oauth_metadata_available {
            return Err(Failure::Unsupported);
        }
        Ok(Self {
            homeserver: discovery.homeserver,
            password,
            sso: discovery.sso,
            oauth: discovery.oauth_metadata_available,
        })
    }

    fn supports(&self, method: BrowserMethod) -> bool {
        match method {
            BrowserMethod::Sso => self.sso,
            BrowserMethod::OAuth => self.oauth,
        }
    }
}

impl Engine {
    async fn browser(
        &mut self,
        profile: &Profile,
        options: &LoginOptions,
        method: BrowserMethod,
    ) -> Result<Account, Failure> {
        if !options.supports(method) {
            return Err(Failure::Unsupported);
        }
        let pending = profile
            .begin_browser(options.homeserver.clone(), method)
            .await?;
        let (cancel, receiver) = watch::channel(false);
        // One ephemeral handoff. Only Rust accepts callbacks and exchanges credentials.
        self.post(Event::OpenBrowser {
            url: pending.browser_url().to_owned(),
        })
        .await;
        let finish = pending.finish(receiver);
        tokio::pin!(finish);
        loop {
            tokio::select! {
                biased;
                command = self.commands.recv() => {
                    if matches!(command, Some(Command::CancelBrowser) | None) {
                        cancel.send_replace(true);
                        // Wait for SDK / Keychain cleanup before accepting a retry.
                        return finish.await.map_err(Into::into);
                    }
                }
                result = &mut finish => return result.map_err(Into::into),
            }
        }
    }

    async fn post(&self, event: Event) {
        let _ = self.ordered.send(event).await;
    }

    pub async fn run(mut self, fixture: u8) {
        if let Err(error) = self.sessions(fixture).await {
            self.post(Event::Error { error }).await;
        }
    }

    async fn sessions(&mut self, fixture: u8) -> Result<(), Failure> {
        let profile = profile(fixture)?;
        let mut account = profile.restore().await?;
        let mut epoch = 0;
        loop {
            if let Some(active) = account.take() {
                epoch += 1;
                self.post(Event::SignedIn {
                    epoch,
                    user: active.user_id(),
                })
                .await;
                self.connected(active, epoch).await?;
                self.rooms.send_replace(None);
                self.timeline.send_replace(None);
                self.security.send_replace(None);
            }
            self.post(Event::SignedOut).await;
            let mut server = None;
            while let Some(command) = self.commands.recv().await {
                match command {
                    Command::Discover(input) => {
                        server = None;
                        match profile
                            .discover(&input)
                            .await
                            .map_err(|_| Failure::Discovery)
                            .and_then(LoginOptions::from_discovery)
                        {
                            Ok(options) => {
                                server = Some(options.clone());
                                self.post(Event::Server { server: options }).await;
                            }
                            Err(error) => self.post(Event::Error { error }).await,
                        }
                    }
                    Command::Browser(method) => {
                        let Some(options) = &server else {
                            self.post(Event::Error {
                                error: Failure::Discovery,
                            })
                            .await;
                            continue;
                        };
                        match Box::pin(self.browser(&profile, options, method)).await {
                            Ok(open) => {
                                account = Some(open);
                                break;
                            }
                            Err(error) => self.post(Event::Error { error }).await,
                        }
                    }
                    Command::Login(user, password) => {
                        let Some(options) = server.as_ref().filter(|s| s.password) else {
                            self.post(Event::Error {
                                error: Failure::Discovery,
                            })
                            .await;
                            continue;
                        };
                        match profile
                            .login_password(options.homeserver.clone(), user, password)
                            .await
                        {
                            Ok(open) => {
                                account = Some(open);
                                break;
                            }
                            Err(error) => {
                                self.post(Event::Error {
                                    error: error.into(),
                                })
                                .await
                            }
                        }
                    }
                    _ => {}
                }
            }
            if account.is_none() {
                return Ok(());
            }
        }
    }

    async fn connected(&mut self, account: Account, epoch: u64) -> Result<(), Failure> {
        let user = account.user_id();
        let mut rooms = account
            .room_updates()
            .filter(|s| std::future::ready(s.account_instance == account.instance_id()))
            .then(|snapshot| Event::rooms(&account, epoch, snapshot))
            .boxed();
        let mut session = account.session_state();
        let mut timeline: BoxStream<'static, ConversationSnapshot> =
            futures_util::stream::pending().boxed();
        let mut current: Option<Conversation> = None;
        let mut previews = futures_util::stream::FuturesUnordered::new();
        let mut uploads = futures_util::stream::FuturesUnordered::new();
        let security = Security::new(&account);
        let mut security_updates = security.subscribe();
        let initial = security_updates.borrow_and_update().clone();
        self.security
            .send_replace(Some(Arc::new(Event::security(epoch, initial, &user))));
        let mut security_ops: futures_util::stream::FuturesUnordered<
            Pin<Box<dyn Future<Output = Event> + Send>>,
        > = futures_util::stream::FuturesUnordered::new();
        let mut selected = Selection::default();
        loop {
            tokio::select! {
                biased;
                _ = session.changed() => return Err(Failure::Revoked),
                Ok(()) = self.selection.changed() => {
                    let next = self.selection.borrow_and_update().clone();
                    if next.epoch != epoch || next.generation <= selected.generation { continue; }
                    selected = next;
                    current = None;
                    previews.clear();
                    self.timeline.send_replace(None);
                    let id = (!selected.room.is_empty()).then_some(selected.room.as_str());
                    account.select_room(id);
                    // Replacing the stream drops its SDK listeners and any in-flight open.
                    timeline = match id {
                        Some(room) => account.conversation_updates(room.into(), selected.generation).boxed(),
                        None => futures_util::stream::pending().boxed(),
                    };
                }
                Some(()) = previews.next(), if !previews.is_empty() => (),
                Some(result) = uploads.next(), if !uploads.is_empty() => self.post(result).await,
                Some(result) = security_ops.next(), if !security_ops.is_empty() => self.post(result).await,
                Ok(()) = security_updates.changed() => {
                    let snapshot = security_updates.borrow_and_update().clone();
                    self.security
                        .send_replace(Some(Arc::new(Event::security(epoch, snapshot, &user))));
                }
                Some(command) = self.commands.recv() => match command {
                    Command::Preview(fetch) => {
                        if let Some(conversation) = &current
                            && fetch.epoch == epoch && fetch.generation == selected.generation
                            && previews.len() < 3 {
                            previews.push(fetch.run(conversation.clone()));
                        }
                        // Dropping an unmatched request closes its one-shot reply.
                    }
                    Command::Upload(upload) => {
                        if let Some(conversation) = &current
                            && upload.epoch == epoch && upload.generation == selected.generation
                            && *session.borrow() == SessionState::Active {
                            // Accepted sends stay pinned to the original conversation across switches.
                            uploads.push(upload.run(conversation.clone()));
                        } else {
                            self.post(Event::Result { epoch: upload.epoch, request: upload.request, error: Some(Failure::Stale) }).await;
                        }
                    }
                    Command::Logout(id) if id == epoch => {
                        match account.logout().await {
                            Ok(()) => return Ok(()),
                            Err(error) => self.post(Event::Error { error: error.into() }).await,
                        }
                    }
                    Command::Send { epoch: id, generation, request, text } => {
                        let error = match &current {
                            Some(conversation) if id == epoch && generation == selected.generation
                                && *session.borrow() == SessionState::Active => {
                                conversation.send(text, &[]).await.err().map(|_| Failure::Queue)
                            }
                            _ => Some(Failure::Stale),
                        };
                        self.post(Event::Result { epoch: id, request, error }).await;
                    }
                    Command::Favorite { epoch: id, request, room, value } if id == epoch => {
                        let error = account.set_favourite(&room, value).await.err().map(|_| Failure::Favorite);
                        self.post(Event::Result { epoch, request, error }).await;
                    }
                    Command::Security { epoch: id, request, action } => {
                        if id != epoch || *session.borrow() != SessionState::Active {
                            self.post(Event::Result { epoch: id, request, error: Some(Failure::Stale) }).await;
                        } else if security_ops.len() >= 4 {
                            self.post(Event::Result {
                                epoch: id,
                                request,
                                error: Some(Failure::SecurityUnavailable),
                            })
                            .await;
                        } else {
                            let svc = security.clone();
                            security_ops.push(Box::pin(async move {
                                match action {
                                    SecurityCommand::Refresh => Event::Result {
                                        epoch: id,
                                        request,
                                        error: svc.refresh().await.err().map(Into::into),
                                    },
                                    SecurityCommand::VerifySelf => Event::Result {
                                        epoch: id,
                                        request,
                                        error: svc.request_self_verification().await.err().map(Into::into),
                                    },
                                    SecurityCommand::VerifyDevice(device) => Event::Result {
                                        epoch: id,
                                        request,
                                        error: svc.request_verification(device).await.err().map(Into::into),
                                    },
                                    SecurityCommand::Accept => Event::Result {
                                        epoch: id,
                                        request,
                                        error: svc.accept_verification().await.err().map(Into::into),
                                    },
                                    SecurityCommand::Confirm => Event::Result {
                                        epoch: id,
                                        request,
                                        error: svc.confirm_verification().await.err().map(Into::into),
                                    },
                                    SecurityCommand::Cancel(mismatch) => Event::Result {
                                        epoch: id,
                                        request,
                                        error: svc.cancel_verification(mismatch).await.err().map(Into::into),
                                    },
                                    SecurityCommand::Recover(key) => Event::Result {
                                        epoch: id,
                                        request,
                                        error: svc.recover(key).await.err().map(Into::into),
                                    },
                                    SecurityCommand::SetupBackup => match svc.setup_backup().await {
                                        Ok(key) => Event::RecoveryKey { epoch: id, request, key },
                                        Err(error) => Event::Result {
                                            epoch: id,
                                            request,
                                            error: Some(error.into()),
                                        },
                                    },
                                }
                            }));
                        }
                    }
                    _ => {}
                },
                snapshot = rooms.next() => {
                    let Some(snapshot) = snapshot else { return Err(Failure::Restore) };
                    self.rooms.send_replace(Some(Arc::new(snapshot)));
                }
                snapshot = timeline.next() => {
                    let Some(mut snapshot) = snapshot else {
                        current = None;
                        timeline = futures_util::stream::pending().boxed();
                        continue;
                    };
                    if snapshot.account_instance != account.instance_id()
                        || snapshot.generation != selected.generation || snapshot.room_id != selected.room {
                        continue;
                    }
                    current = snapshot.conversation.take();
                    self.timeline.send_replace(Some(Arc::new(Event::timeline(epoch, snapshot, &user))));
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn browser_only_homeservers_do_not_need_password_or_named_providers() {
        let mut discovery = twayblade_core::LoginDiscovery {
            homeserver: "https://example.org/".into(),
            legacy_flows: Some(vec!["m.login.sso".into(), "m.login.token".into()]),
            oauth_metadata_available: true,
            sso: true,
            identity_providers: Vec::new(),
        };
        let Ok(options) = LoginOptions::from_discovery(discovery.clone()) else {
            panic!()
        };
        assert!(options.supports(BrowserMethod::Sso) && options.supports(BrowserMethod::OAuth));
        assert!(!options.password);
        discovery.legacy_flows = None;
        discovery.sso = false;
        assert!(LoginOptions::from_discovery(discovery.clone()).is_ok());
        discovery.oauth_metadata_available = false;
        assert!(matches!(
            LoginOptions::from_discovery(discovery),
            Err(Failure::Unsupported)
        ));
    }
}
