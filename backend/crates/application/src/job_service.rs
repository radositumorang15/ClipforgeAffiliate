use async_trait::async_trait;
use chrono::Utc;
use domain::entities::Job;
use domain::ports::JobRepository;
use domain::value::{JobId, JobKind, JobStatus, ProjectId};
use domain::DomainError;
use std::collections::HashMap;
use std::sync::Arc;
use tokio::sync::{Mutex, Semaphore};
use tokio_util::sync::CancellationToken;
use tracing::{error, info, warn};

pub struct JobContext {
    pub job: Job,
    pub cancel: CancellationToken,
    jobs: Arc<dyn JobRepository>,
}

impl JobContext {
    pub async fn report_progress(&self, progress: f64) {
        let clamped = progress.clamp(0.0, 1.0);
        if let Err(e) = self.jobs.update_progress(self.job.id, clamped).await {
            warn!("Gagal update progress job {}: {e}", self.job.id);
        }
    }
}

#[async_trait]
pub trait JobHandler: Send + Sync {
    async fn handle(&self, ctx: JobContext) -> Result<Option<String>, DomainError>;
}

pub struct JobService {
    jobs: Arc<dyn JobRepository>,
    handlers: HashMap<JobKind, Arc<dyn JobHandler>>,
    semaphores: HashMap<JobKind, Arc<Semaphore>>,
    active_tokens: Arc<Mutex<HashMap<JobId, CancellationToken>>>,
}

impl JobService {
    pub fn new(jobs: Arc<dyn JobRepository>) -> Self {
        let mut semaphores = HashMap::new();
        semaphores.insert(JobKind::RenderPreview, Arc::new(Semaphore::new(1)));
        semaphores.insert(JobKind::RenderFinal, Arc::new(Semaphore::new(1)));
        semaphores.insert(JobKind::Tts, Arc::new(Semaphore::new(2)));
        semaphores.insert(JobKind::Script, Arc::new(Semaphore::new(2)));
        semaphores.insert(JobKind::Subtitle, Arc::new(Semaphore::new(2)));
        Self {
            jobs,
            handlers: HashMap::new(),
            semaphores,
            active_tokens: Arc::new(Mutex::new(HashMap::new())),
        }
    }

    pub fn register_handler(&mut self, kind: JobKind, handler: Arc<dyn JobHandler>) {
        self.handlers.insert(kind, handler);
    }

    pub async fn enqueue(
        &self,
        project_id: Option<ProjectId>,
        kind: JobKind,
        payload: Option<String>,
    ) -> Result<Job, DomainError> {
        let now = Utc::now();
        let job = Job {
            id: JobId::new(),
            project_id,
            kind,
            status: JobStatus::Queued,
            progress: 0.0,
            payload,
            error: None,
            attempts: 0,
            created_at: now,
            updated_at: now,
        };
        self.jobs.create(&job).await?;
        Ok(job)
    }

    pub async fn cancel(&self, id: JobId) -> Result<Job, DomainError> {
        if let Some(token) = self.active_tokens.lock().await.remove(&id) {
            token.cancel();
        }
        self.jobs.cancel(id).await?;
        self.jobs.get(id).await
    }

    pub fn spawn_worker(self: Arc<Self>, shutdown: CancellationToken) {
        tokio::spawn(async move {
            if let Ok(requeued) = self.jobs.requeue_running().await {
                if requeued > 0 {
                    info!("Memulihkan {requeued} job yang terhenti sebelumnya");
                }
            }

            loop {
                tokio::select! {
                    _ = shutdown.cancelled() => {
                        info!("Job worker berhenti");
                        break;
                    }
                    _ = tokio::time::sleep(std::time::Duration::from_millis(400)) => {
                        match self.jobs.claim_next().await {
                            Ok(Some(job)) => {
                                let service = self.clone();
                                let job_shutdown = shutdown.child_token();
                                tokio::spawn(async move {
                                    service.execute_job(job, job_shutdown).await;
                                });
                            }
                            Ok(None) => {}
                            Err(e) => {
                                warn!("Gagal mengambil job berikutnya: {e}");
                            }
                        }
                    }
                }
            }
        });
    }

    async fn execute_job(&self, job: Job, cancel: CancellationToken) {
        let job_id = job.id;
        let kind = job.kind;

        let Some(handler) = self.handlers.get(&kind).cloned() else {
            let _ = self
                .jobs
                .fail(job_id, format!("Tidak ada handler untuk job {:?}", kind))
                .await;
            return;
        };

        let permit = if let Some(sem) = self.semaphores.get(&kind) {
            match sem.clone().acquire_owned().await {
                Ok(p) => Some(p),
                Err(_) => return,
            }
        } else {
            None
        };

        self.active_tokens.lock().await.insert(job_id, cancel.clone());

        let ctx = JobContext {
            job: job.clone(),
            cancel: cancel.clone(),
            jobs: self.jobs.clone(),
        };

        let result = handler.handle(ctx).await;

        self.active_tokens.lock().await.remove(&job_id);
        drop(permit);

        if cancel.is_cancelled() {
            let _ = self.jobs.cancel(job_id).await;
            return;
        }

        match result {
            Ok(out_payload) => {
                if let Err(e) = self.jobs.complete(job_id, out_payload).await {
                    error!("Gagal menyelesaikan job {job_id}: {e}");
                }
            }
            Err(e) => {
                error!("Job {job_id} ({kind:?}) gagal: {e}");
                let _ = self.jobs.fail(job_id, e.to_string()).await;
            }
        }
    }
}
