-- AffiliateClip Initial Schema (PRD v0.3 Section 8)

CREATE TABLE IF NOT EXISTS characters (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  identity_prompt TEXT NOT NULL,
  negative_notes TEXT,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS character_refs (
  id TEXT PRIMARY KEY,
  character_id TEXT NOT NULL REFERENCES characters(id) ON DELETE CASCADE,
  path TEXT NOT NULL,
  label TEXT,
  sort_order INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS outfits (
  id TEXT PRIMARY KEY,
  character_id TEXT REFERENCES characters(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  type TEXT NOT NULL,
  description TEXT,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS outfit_refs (
  id TEXT PRIMARY KEY,
  outfit_id TEXT NOT NULL REFERENCES outfits(id) ON DELETE CASCADE,
  path TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS products (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT,
  is_wearable INTEGER NOT NULL DEFAULT 0,
  benefits TEXT NOT NULL,
  price TEXT,
  cta TEXT,
  platform TEXT,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS product_photos (
  id TEXT PRIMARY KEY,
  product_id TEXT NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  path TEXT NOT NULL,
  sort_order INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS projects (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  character_id TEXT NOT NULL REFERENCES characters(id),
  product_id TEXT NOT NULL REFERENCES products(id),
  outfit_id TEXT REFERENCES outfits(id),
  template TEXT NOT NULL,
  target_duration_sec INTEGER NOT NULL,
  language TEXT NOT NULL DEFAULT 'id',
  setting TEXT,
  status TEXT NOT NULL,
  style_preset TEXT,
  ai_label INTEGER NOT NULL DEFAULT 1,
  is_favorite INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS scenes (
  id TEXT PRIMARY KEY,
  project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  idx INTEGER NOT NULL,
  narration TEXT,
  on_screen_text TEXT,
  visual_description TEXT NOT NULL,
  camera_motion TEXT,
  outfit_id TEXT REFERENCES outfits(id),
  duration_sec REAL NOT NULL,
  keyframe_status TEXT NOT NULL DEFAULT 'pending',
  clip_status TEXT NOT NULL DEFAULT 'pending',
  active_keyframe_id TEXT,
  active_clip_id TEXT,
  use_ken_burns_fallback INTEGER NOT NULL DEFAULT 0,
  UNIQUE (project_id, idx)
);

CREATE TABLE IF NOT EXISTS assets (
  id TEXT PRIMARY KEY,
  project_id TEXT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  scene_id TEXT REFERENCES scenes(id) ON DELETE SET NULL,
  kind TEXT NOT NULL,
  version INTEGER NOT NULL DEFAULT 1,
  path TEXT NOT NULL,
  sha256 TEXT,
  width INTEGER,
  height INTEGER,
  duration_sec REAL,
  source TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS prompt_bundles (
  id TEXT PRIMARY KEY,
  scene_id TEXT NOT NULL REFERENCES scenes(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,
  prompt_text TEXT NOT NULL,
  reference_paths TEXT NOT NULL,
  expected_filename TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS import_candidates (
  id TEXT PRIMARY KEY,
  source_path TEXT NOT NULL,
  sha256 TEXT NOT NULL UNIQUE,
  detected_scene_idx INTEGER,
  assigned_scene_id TEXT,
  status TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS jobs (
  id TEXT PRIMARY KEY,
  project_id TEXT REFERENCES projects(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,
  status TEXT NOT NULL,
  progress REAL NOT NULL DEFAULT 0,
  payload TEXT,
  error TEXT,
  attempts INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_scenes_project_id ON scenes(project_id, idx);
CREATE INDEX IF NOT EXISTS idx_assets_project_scene ON assets(project_id, scene_id, kind);
CREATE INDEX IF NOT EXISTS idx_imports_status_created ON import_candidates(status, created_at);
CREATE INDEX IF NOT EXISTS idx_jobs_status_created ON jobs(status, created_at);
