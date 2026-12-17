//! Isolated storage for a second desktop client. No legacy credential migration.
use super::{
    Account, AuthContext, AuthError, InstanceLock, OAuthLogin, SsoLogin, lock_directory,
    login_device, restore_in,
};
use crate::{DiscoveryError, LoginDiscovery};
use directories::ProjectDirs;
use tokio::sync::watch;
use twayblade_platform::SessionStore;
use url::Url;
use zeroize::Zeroizing;

/// Keep this profile alive until its account and subscriptions have stopped.
pub struct Profile {
    context: AuthContext,
    _lock: InstanceLock,
    fixture_server: Option<&'static str>,
}

impl Profile {
    pub fn glassblade() -> Result<Self, AuthError> {
        let dirs = ProjectDirs::from("", "Glassblade", "Glassblade").ok_or(AuthError::Storage)?;
        Self::open(AuthContext {
            data_dir: dirs.data_local_dir().to_owned(),
            session_store: SessionStore::new("dev.glassblade.matrix"),
            root_certificate: None,
        })
    }

    fn open(context: AuthContext) -> Result<Self, AuthError> {
        let lock = lock_directory(&context.data_dir)?;
        Ok(Self {
            context,
            _lock: lock,
            fixture_server: None,
        })
    }

    #[cfg(feature = "local-fixture")]
    pub fn fixture(root: &std::path::Path, kind: u8) -> Result<Self, AuthError> {
        let (directory, server) = match kind {
            1 => ("integration", "https://127.0.0.1:18448/"),
            2 => ("sso", "https://127.0.0.1:20448/"),
            3 => ("oauth", "https://127.0.0.1:19448/"),
            _ => return Err(AuthError::Storage),
        };
        let root = root.join(directory);
        let pem = std::fs::read(root.join("ca.crt")).map_err(|_| AuthError::Storage)?;
        let certificate =
            matrix_sdk::reqwest::Certificate::from_pem(&pem).map_err(|_| AuthError::Storage)?;
        let mut profile = Self::open(AuthContext {
            data_dir: root.join("glassblade"),
            session_store: SessionStore::new(&format!("dev.glassblade.matrix.fixture.{directory}")),
            root_certificate: Some(certificate),
        })?;
        profile.fixture_server = Some(server);
        Ok(profile)
    }

    fn allows(&self, server: &str) -> bool {
        self.fixture_server.is_none_or(|fixed| fixed == server)
    }

    pub async fn discover(&self, server: &str) -> Result<LoginDiscovery, DiscoveryError> {
        #[cfg(feature = "local-fixture")]
        if let Some(certificate) = &self.context.root_certificate {
            if !self.allows(server) {
                return Err(DiscoveryError::InvalidHomeserver);
            }
            let client = matrix_sdk::Client::builder()
                .homeserver_url(server)
                .add_root_certificates(vec![certificate.clone()])
                .build()
                .await
                .map_err(|_| DiscoveryError::Connection)?;
            return crate::discover_client(client).await;
        }
        crate::discover_login(server).await
    }

    pub async fn begin_browser(
        &self,
        server: String,
        method: BrowserMethod,
    ) -> Result<BrowserLogin, AuthError> {
        if !self.allows(&server) {
            return Err(AuthError::Login);
        }
        let context = self.context.clone();
        let login = match method {
            BrowserMethod::Sso => BrowserLogin::Sso(
                SsoLogin::begin_attempt(context, server, None, None, "Glassblade").await?,
            ),
            BrowserMethod::OAuth => BrowserLogin::OAuth(
                OAuthLogin::begin_attempt(context, server, None, "Glassblade").await?,
            ),
        };
        if !valid_authorization_url(login.url(), method) {
            // Run the usual cancellation cleanup, including the pending Keychain entry.
            let _ = login.finish(watch::channel(true).1).await;
            return Err(AuthError::Callback);
        }
        Ok(login)
    }

    pub async fn restore(&self) -> Result<Option<Account>, AuthError> {
        restore_in(&self.context).await
    }

    pub async fn login_password(
        &self,
        homeserver: String,
        username: String,
        password: Zeroizing<String>,
    ) -> Result<Account, AuthError> {
        if !self.allows(&homeserver) {
            return Err(AuthError::Login);
        }
        login_device(&self.context, homeserver, username, password, "Glassblade").await
    }
}

#[derive(Clone, Copy)]
pub enum BrowserMethod {
    Sso,
    OAuth,
}

/// A single in-flight login. Never log the URL or retain it in account snapshots.
pub enum BrowserLogin {
    Sso(SsoLogin),
    OAuth(OAuthLogin),
}

impl BrowserLogin {
    fn url(&self) -> &Url {
        match self {
            Self::Sso(flow) => &flow.url,
            Self::OAuth(flow) => &flow.url,
        }
    }

    pub fn browser_url(&self) -> &str {
        self.url().as_str()
    }

    pub async fn finish(self, cancel: watch::Receiver<bool>) -> Result<Account, AuthError> {
        match self {
            Self::Sso(flow) => flow.finish(cancel).await,
            Self::OAuth(flow) => flow.finish(cancel).await,
        }
    }
}

fn valid_authorization_url(url: &Url, method: BrowserMethod) -> bool {
    if url.scheme() != "https"
        || url.host_str().is_none()
        || !url.username().is_empty()
        || url.password().is_some()
        || url.fragment().is_some()
        || url.as_str().len() > 16384
    {
        return false;
    }
    if matches!(method, BrowserMethod::Sso) {
        return true;
    }
    let mut methods = url
        .query_pairs()
        .filter(|(key, _)| key == "code_challenge_method");
    let mut challenges = url.query_pairs().filter(|(key, _)| key == "code_challenge");
    methods.next().is_some_and(|(_, value)| value == "S256")
        && methods.next().is_none()
        && challenges
            .next()
            .is_some_and(|(_, value)| !value.is_empty())
        && challenges.next().is_none()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn browser_handoff_requires_https_and_oauth_requires_s256() {
        let check =
            |input: &str, method| valid_authorization_url(&Url::parse(input).unwrap(), method);
        assert!(check("https://example.org/login", BrowserMethod::Sso));
        assert!(!check("http://example.org/login", BrowserMethod::Sso));
        assert!(!check("https://user@example.org/login", BrowserMethod::Sso));
        assert!(!check("https://example.org/login", BrowserMethod::OAuth));
        let prefix = "https://example.org/?code_challenge=example&code_challenge_method=";
        for suffix in [
            "plain",
            "S256&code_challenge_method=plain",
            "S256&code_challenge=",
        ] {
            assert!(!check(&format!("{prefix}{suffix}"), BrowserMethod::OAuth));
        }
        assert!(check(&format!("{prefix}S256"), BrowserMethod::OAuth));
    }
}
