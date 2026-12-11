use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::sync::Arc;
use tokio::sync::RwLock;

#[derive(Clone, Debug, Serialize, Deserialize, Default)]
pub struct Rect {
    #[serde(default)]
    pub kind: String,
    #[serde(default, rename = "type")]
    pub popup_type: String,
    #[serde(default)]
    pub screen: String,
    #[serde(default)]
    pub x: f64,
    #[serde(default)]
    pub y: f64,
    #[serde(default)]
    pub w: f64,
    #[serde(default)]
    pub h: f64,
    #[serde(default)]
    pub opened_at: f64,
}

#[derive(Clone, Default)]
pub struct GeometryState {
    pub popup: Option<Rect>,
    pub island: Option<Rect>,
}

pub type Geometry = Arc<RwLock<GeometryState>>;

pub fn new() -> Geometry {
    Arc::new(RwLock::new(GeometryState::default()))
}

pub async fn update(geometry: &Geometry, rect: Rect) -> Result<(), String> {
    let mut state = geometry.write().await;
    match rect.kind.as_str() {
        "popup" => {
            state.popup = Some(rect);
            Ok(())
        }
        "island" => {
            state.island = Some(rect);
            Ok(())
        }
        _ => Err("geçersiz rect kind".into()),
    }
}

pub async fn clear(geometry: &Geometry, kind: &str) {
    let mut state = geometry.write().await;
    match kind {
        "popup" => state.popup = None,
        "island" => state.island = None,
        _ => {}
    }
}

pub async fn snapshot(geometry: &Geometry) -> (Vec<Rect>, String, String, f64) {
    let state = geometry.read().await;
    let mut rects = Vec::new();
    let mut popup_type = String::new();
    let mut screen = String::new();
    let mut opened_at = 0.0;
    if let Some(r) = &state.popup {
        rects.push(r.clone());
        popup_type = r.popup_type.clone();
        screen = r.screen.clone();
        opened_at = r.opened_at;
    }
    if let Some(r) = &state.island {
        rects.push(r.clone());
        popup_type = r.popup_type.clone();
        screen = r.screen.clone();
        opened_at = r.opened_at;
    }
    (rects, popup_type, screen, opened_at)
}

pub async fn has_rects(geometry: &Geometry) -> bool {
    let state = geometry.read().await;
    state.popup.is_some() || state.island.is_some()
}

pub async fn handle(geometry: &Geometry, cmd: &str, args: &Value) {
    match cmd {
        "rect_update" => {
            if let Ok(rect) = serde_json::from_value::<Rect>(args.clone()) {
                let _ = update(geometry, rect).await;
            }
        }
        "rect_clear" => {
            if let Some(kind) = args.get("kind").and_then(|v| v.as_str()) {
                clear(geometry, kind).await;
            }
        }
        _ => {}
    }
}

pub fn outside(rects: &[Rect], x: f64, y: f64, margin: f64) -> bool {
    if rects.is_empty() {
        return false;
    }
    // Üst bar bandı: bar kontrolleri popup kapatmaz.
    if y < 60.0 {
        return false;
    }
    for r in rects {
        if x >= r.x - margin
            && x <= r.x + r.w + margin
            && y >= r.y - margin
            && y <= r.y + r.h + margin
        {
            return false;
        }
    }
    true
}

pub fn close_event(popup_type: &str, screen: &str) -> Value {
    json!({"action": "close", "type": popup_type, "screen": screen})
}
