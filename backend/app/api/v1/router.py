from fastapi import APIRouter

from app.api.v1.attendance import router as attendance_router
from app.api.v1.auth import router as auth_router
from app.api.v1.classes import router as classes_router
from app.api.v1.auth import router as auth_router
from app.api.v1.health import router as health_router
from app.api.v1.records import router as records_router
from app.api.v1.corrections import router as corrections_router
from app.api.v1.sessions import router as sessions_router
from app.api.v1.reports import router as reports_router

api_router = APIRouter()
api_router.include_router(health_router)
api_router.include_router(auth_router)
api_router.include_router(classes_router)
api_router.include_router(attendance_router)
api_router.include_router(corrections_router)
api_router.include_router(sessions_router)
api_router.include_router(records_router)
api_router.include_router(reports_router)
