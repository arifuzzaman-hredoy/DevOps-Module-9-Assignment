use std::time::{Duration, Instant};

use axum::{
    Json,
    extract::{Path, Query, State},
    http::StatusCode,
    response::IntoResponse,
};
use serde::Deserialize;

/// BazarBD API version served by this build. Task 7 bumps this v1 -> v2
/// to prove a zero-downtime rolling deployment through CodePipeline.
pub const APP_VERSION: &str = "v1";

#[derive(Deserialize)]
pub struct StressQuery {
    pub seconds: Option<u64>,
}

fn instance_identity() -> (String, String) {
    (
        std::env::var("INSTANCE_ID").unwrap_or_else(|_| "unknown".to_string()),
        std::env::var("AWS_AZ").unwrap_or_else(|_| "unknown".to_string()),
    )
}

pub async fn version_check() -> Json<serde_json::Value> {
    let (instance_id, az) = instance_identity();
    Json(serde_json::json!({
        "service": "bazarbd-backend",
        "version": APP_VERSION,
        "status": "ok",
        "instance_id": instance_id,
        "az": az,
    }))
}

pub async fn instance_info() -> Json<serde_json::Value> {
    let (instance_id, az) = instance_identity();
    Json(serde_json::json!({
        "service": "bazarbd-backend",
        "version": APP_VERSION,
        "instance_id": instance_id,
        "az": az,
        "hostname": std::env::var("HOSTNAME").unwrap_or_else(|_| "unknown".to_string()),
    }))
}

/// Deliberately CPU-bound endpoint used only for the Task 5 load test.
/// Burns one core for `seconds` (clamped 1..=10) on a blocking thread so
/// the async health-check path stays responsive while CPU spikes.
pub async fn stress_check(Query(q): Query<StressQuery>) -> Json<serde_json::Value> {
    let seconds = q.seconds.unwrap_or(2).clamp(1, 10);
    let checksum = tokio::task::spawn_blocking(move || {
        let start = Instant::now();
        let mut x: u64 = 0x1234_5678_9abc_def0;
        while start.elapsed() < Duration::from_secs(seconds) {
            x = x
                .wrapping_mul(6364136223846793005)
                .wrapping_add(1442695040888963407);
            x ^= x >> 33;
            std::hint::black_box(x);
        }
        x
    })
    .await
    .unwrap_or(0);
    let (instance_id, az) = instance_identity();
    Json(serde_json::json!({
        "service": "bazarbd-backend",
        "version": APP_VERSION,
        "burned_seconds": seconds,
        "checksum": checksum,
        "instance_id": instance_id,
        "az": az,
    }))
}
use uuid::Uuid;

use crate::{
    auth::AuthenticatedUser,
    errors::AppError,
    models::{
        CreateTaskRequest, HealthResponse, PaginatedTasks, PaginationMetadata, PaginationQuery,
        Task, UpdateTaskRequest,
    },
    state::AppState,
};

pub async fn health_check() -> Json<HealthResponse> {
    Json(HealthResponse {
        status: "healthy".to_string(),
        service: "bazarbd-backend".to_string(),
    })
}

pub async fn readiness_check(
    State(state): State<AppState>,
) -> Result<Json<HealthResponse>, AppError> {
    sqlx::query_scalar::<_, i32>("SELECT 1")
        .fetch_one(&state.pool)
        .await
        .map(|_| {
            Json(HealthResponse {
                status: "ready".to_string(),
                service: "bazarbd-backend".to_string(),
            })
        })
        .map_err(|error| {
            tracing::error!("Database readiness check failed: {}", error);
            AppError::service_unavailable("Database unavailable")
        })
}

pub async fn create_task(
    State(state): State<AppState>,
    user: AuthenticatedUser,
    payload: Result<Json<CreateTaskRequest>, axum::extract::rejection::JsonRejection>,
) -> Result<(StatusCode, Json<Task>), AppError> {
    let payload = payload?;
    payload.validate()?;

    let task = state.tasks.create_task(user.id, &payload).await?;
    Ok((StatusCode::CREATED, Json(task)))
}

pub async fn list_tasks(
    State(state): State<AppState>,
    user: AuthenticatedUser,
    query: Result<Query<PaginationQuery>, axum::extract::rejection::QueryRejection>,
) -> Result<Json<PaginatedTasks>, AppError> {
    let Query(query) = query?;
    let pagination = query.validate()?;
    let (tasks, total) = tokio::try_join!(
        state.tasks.list_tasks(user.id, &pagination),
        state.tasks.count_tasks(user.id, pagination.completed)
    )?;
    let total_pages = (total / pagination.limit) as u64 + u64::from(total % pagination.limit != 0);

    Ok(Json(PaginatedTasks {
        data: tasks,
        pagination: PaginationMetadata {
            page: pagination.page,
            limit: pagination.limit as u32,
            total,
            total_pages,
        },
    }))
}

pub async fn route_not_found() -> impl IntoResponse {
    AppError::not_found("ROUTE_NOT_FOUND", "Route not found")
}

pub async fn method_not_allowed() -> impl IntoResponse {
    AppError::method_not_allowed()
}

pub async fn get_task(
    State(state): State<AppState>,
    user: AuthenticatedUser,
    Path(id): Path<String>,
) -> Result<Json<Task>, AppError> {
    let task_id = Uuid::parse_str(&id)
        .map_err(|_| AppError::bad_request("INVALID_UUID", "Invalid UUID format"))?;

    let task = state.tasks.get_task_by_id(user.id, task_id).await?;
    let task = task.ok_or_else(|| AppError::not_found("TASK_NOT_FOUND", "Task not found"))?;

    Ok(Json(task))
}

pub async fn update_task(
    State(state): State<AppState>,
    user: AuthenticatedUser,
    Path(id): Path<String>,
    payload: Result<Json<UpdateTaskRequest>, axum::extract::rejection::JsonRejection>,
) -> Result<Json<Task>, AppError> {
    let task_id = Uuid::parse_str(&id)
        .map_err(|_| AppError::bad_request("INVALID_UUID", "Invalid UUID format"))?;

    let payload = payload?;
    payload.validate()?;

    let task = state.tasks.update_task(user.id, task_id, payload.0).await?;
    let task = task.ok_or_else(|| AppError::not_found("TASK_NOT_FOUND", "Task not found"))?;

    Ok(Json(task))
}

pub async fn delete_task(
    State(state): State<AppState>,
    user: AuthenticatedUser,
    Path(id): Path<String>,
) -> Result<StatusCode, AppError> {
    let task_id = Uuid::parse_str(&id)
        .map_err(|_| AppError::bad_request("INVALID_UUID", "Invalid UUID format"))?;

    let deleted = state.tasks.delete_task(user.id, task_id).await?;
    if !deleted {
        return Err(AppError::not_found("TASK_NOT_FOUND", "Task not found"));
    }

    Ok(StatusCode::NO_CONTENT)
}
