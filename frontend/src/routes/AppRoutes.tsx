import { Navigate, Route, Routes } from "react-router-dom";

import { AppShell } from "@/layouts/AppShell";
import { LandingPage } from "@/pages/LandingPage";
import { LoginPage } from "@/pages/LoginPage";
import { PrivacyPage } from "@/pages/PrivacyPage";
import { TakeAttendancePage } from "@/pages/TakeAttendancePage";
import { StudentDashboardPage } from "@/pages/StudentDashboardPage";
import { SessionsPage } from "@/pages/SessionsPage";
export function AppRoutes() {
  return (
    <AppShell>
      <Routes>
        <Route path="/" element={<LandingPage />} />
        <Route path="/privacy" element={<PrivacyPage />} />
        <Route path="/login" element={<LoginPage />} />
        <Route path="*" element={<Navigate to="/" replace />} />
        <Route path="/take/:sessionId" element={<TakeAttendancePage />} />
        <Route path="/me" element={<StudentDashboardPage />} />
        <Route path="/sessions" element={<SessionsPage />} />
      </Routes>
    </AppShell>
  );
}