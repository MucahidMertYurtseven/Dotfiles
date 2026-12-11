use serde_json::Value;
use std::collections::HashMap;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;
use tokio::sync::{broadcast, RwLock};

#[derive(Clone)]
pub struct Hub {
    tx: broadcast::Sender<String>,
    cache: Arc<RwLock<HashMap<String, Value>>>,
    clients: Arc<AtomicUsize>,
}

pub struct ClientGuard {
    hub: Hub,
}

impl Drop for ClientGuard {
    fn drop(&mut self) {
        self.hub.clients.fetch_sub(1, Ordering::SeqCst);
    }
}

impl Hub {
    pub fn new() -> Self {
        let (tx, _) = broadcast::channel(256);
        Self {
            tx,
            cache: Arc::new(RwLock::new(HashMap::new())),
            clients: Arc::new(AtomicUsize::new(0)),
        }
    }

    pub async fn publish(&self, topic: &str, data: Value) {
        self.cache.write().await.insert(topic.to_string(), data.clone());
        let msg = serde_json::json!({"topic": topic, "data": data}).to_string() + "\n";
        let _ = self.tx.send(msg);
    }

    pub fn subscribe(&self) -> broadcast::Receiver<String> {
        self.tx.subscribe()
    }

    pub async fn snapshot(&self) -> Vec<String> {
        let cache = self.cache.read().await;
        let mut out: Vec<String> = cache
            .iter()
            .map(|(topic, data)| {
                serde_json::json!({"topic": topic, "data": data}).to_string() + "\n"
            })
            .collect();
        out.sort();
        out
    }

    pub fn connect_client(&self) -> ClientGuard {
        self.clients.fetch_add(1, Ordering::SeqCst);
        ClientGuard { hub: self.clone() }
    }

    pub fn has_clients(&self) -> bool {
        self.clients.load(Ordering::SeqCst) > 0
    }
}
