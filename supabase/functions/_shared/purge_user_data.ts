import { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";

export interface PurgeSummary {
  deletedAlumnoIds: string[];
  deletedStorageFiles: {
    avatars: number;
    comprobantes: number;
    justificativos: number;
  };
}

function extractStoragePath(urlOrPath: string | null | undefined, bucket: string): string | null {
  if (!urlOrPath || typeof urlOrPath !== "string") return null;
  const trimmed = urlOrPath.trim();
  if (!trimmed) return null;

  const noQuery = trimmed.split("?")[0];
  const publicMarker = `/storage/v1/object/public/${bucket}/`;
  const signMarker = `/storage/v1/object/sign/${bucket}/`;
  const authMarker = `/storage/v1/object/authenticated/${bucket}/`;

  for (const marker of [publicMarker, signMarker, authMarker]) {
    const idx = noQuery.indexOf(marker);
    if (idx !== -1) {
      return decodeURIComponent(noQuery.slice(idx + marker.length));
    }
  }

  if (noQuery.startsWith(`${bucket}/`)) {
    return noQuery.slice(bucket.length + 1);
  }

  if (noQuery.startsWith("http://") || noQuery.startsWith("https://")) {
    return null;
  }

  return noQuery.replace(/^\/+/, "");
}

async function listBucketMatches(
  adminClient: SupabaseClient,
  bucket: string,
  folder: string,
  predicates: string[]
): Promise<string[]> {
  if (predicates.length === 0) return [];
  const matched: string[] = [];
  try {
    const { data, error } = await adminClient.storage.from(bucket).list(folder, { limit: 1000 });
    if (error || !Array.isArray(data)) return [];
    for (const obj of data) {
      if (!obj?.name) continue;
      if (predicates.some((p) => obj.name.includes(p))) {
        matched.push(folder ? `${folder}/${obj.name}` : obj.name);
      }
    }
  } catch {
    // No detener el borrado de cuenta si el listado de un bucket falla
  }
  return matched;
}

async function removeStoragePaths(
  adminClient: SupabaseClient,
  bucket: string,
  paths: Set<string>
): Promise<number> {
  const uniquePaths = Array.from(paths).filter((p) => p.trim().length > 0);
  if (uniquePaths.length === 0) return 0;

  let removed = 0;
  for (let i = 0; i < uniquePaths.length; i += 100) {
    const chunk = uniquePaths.slice(i, i + 100);
    const { data, error } = await adminClient.storage.from(bucket).remove(chunk);
    if (!error && Array.isArray(data)) {
      removed += data.length;
    }
  }
  return removed;
}

/**
 * Purga integralmente todos los datos personales del usuario en PostgreSQL,
 * archivos asociados en Supabase Storage y finalmente su credencial en Auth.
 */
export async function purgeUserDataAndStorage(
  adminClient: SupabaseClient,
  targetUserId: string
): Promise<PurgeSummary> {
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(targetUserId)) {
    throw new Error("Identificador de usuario inválido.");
  }

  const avatarPaths = new Set<string>();
  const comprobantePaths = new Set<string>();
  const justificativoPaths = new Set<string>();

  // 1. Localizar perfiles, alumnos y profesores vinculados antes de eliminar
  const [{ data: perfilRows }, { data: alumnoRows }, { data: profesorRows }] = await Promise.all([
    adminClient.from("perfiles").select("id, avatar_url").or(`id.eq.${targetUserId},user_id.eq.${targetUserId}`),
    adminClient.from("alumnos").select("id, avatar_url").or(`user_id.eq.${targetUserId},perfil_id.eq.${targetUserId}`),
    adminClient.from("profesores").select("id, avatar_url").or(`user_id.eq.${targetUserId},perfil_id.eq.${targetUserId}`),
  ]);

  const perfilIds = new Set<string>([targetUserId]);
  for (const row of perfilRows ?? []) {
    if (row?.id) perfilIds.add(String(row.id));
    const path = extractStoragePath(row?.avatar_url, "avatars");
    if (path) avatarPaths.add(path);
  }

  const alumnoIds: string[] = [];
  for (const row of alumnoRows ?? []) {
    if (row?.id) alumnoIds.push(String(row.id));
    const path = extractStoragePath(row?.avatar_url, "avatars");
    if (path) avatarPaths.add(path);
  }

  for (const row of profesorRows ?? []) {
    const path = extractStoragePath(row?.avatar_url, "avatars");
    if (path) avatarPaths.add(path);
  }

  // Escanear archivos por prefijo en Storage por si quedaron huérfanos de ediciones previas
  const extraAvatars = await listBucketMatches(adminClient, "avatars", "profiles", Array.from(perfilIds));
  for (const p of extraAvatars) avatarPaths.add(p);

  // 2. Si el usuario tiene registros de alumno, recolectar comprobantes/justificativos y borrar cascada
  if (alumnoIds.length > 0) {
    const [{ data: respRows }, { data: justRows }] = await Promise.all([
      adminClient.from("respuestas_encuesta").select("comprobante_url").in("alumno_id", alumnoIds),
      adminClient.from("justificativos_asistencia").select("comprobante_url").in("alumno_id", alumnoIds),
    ]);

    for (const row of respRows ?? []) {
      const path = extractStoragePath(row?.comprobante_url, "comprobantes");
      if (path) comprobantePaths.add(path);
    }
    for (const row of justRows ?? []) {
      const path = extractStoragePath(row?.comprobante_url, "justificativos");
      if (path) justificativoPaths.add(path);
    }

    const [extraComp, extraJust] = await Promise.all([
      listBucketMatches(adminClient, "comprobantes", "comprobantes", alumnoIds),
      listBucketMatches(adminClient, "justificativos", "justificativos", alumnoIds),
    ]);
    for (const p of extraComp) comprobantePaths.add(p);
    for (const p of extraJust) justificativoPaths.add(p);

    await adminClient.from("respuestas_encuesta").delete().in("alumno_id", alumnoIds);
    await adminClient.from("justificativos_asistencia").delete().in("alumno_id", alumnoIds);
    await adminClient.from("asistencia").delete().in("alumno_id", alumnoIds);
    await adminClient.from("inscripciones").delete().in("alumno_id", alumnoIds);
    await adminClient.from("alumnos").delete().in("id", alumnoIds);
  }

  // 3. Desvincular y purgar datos docentes/administrativos personales
  const perfilIdList = Array.from(perfilIds);
  await adminClient.from("solicitudes_aprobacion").delete().in("profesor_id", perfilIdList);
  await adminClient.from("solicitudes_aprobacion").update({ revisado_por: null }).in("revisado_por", perfilIdList);
  await adminClient.from("cursos").update({ profesor_id: null }).in("profesor_id", perfilIdList);
  await adminClient.from("profesores").delete().or(`user_id.eq.${targetUserId},perfil_id.eq.${targetUserId}`);

  // 4. Purgar trazas de IA, soporte, notificaciones, telemetría, impresora y consentimientos
  await Promise.all([
    adminClient.from("assistant_logs").delete().eq("user_id", targetUserId),
    adminClient.from("tickets_soporte").delete().eq("user_id", targetUserId),
    adminClient
      .from("notificaciones")
      .delete()
      .or(`usuario_origen_id.eq.${targetUserId},usuario_destino_id.eq.${targetUserId},datos->>usuario_id.eq.${targetUserId}`),
    adminClient.from("system_exceptions").delete().eq("user_id", targetUserId),
    adminClient.from("configuraciones_impresora").delete().eq("user_id", targetUserId),
    adminClient.from("consentimientos_usuario").delete().eq("user_id", targetUserId),
  ]);

  // 5. Desvincular auditoría en registros operativos de terceros
  await Promise.all([
    adminClient.from("inscripciones").update({ registrado_por: null }).eq("registrado_por", targetUserId),
    adminClient.from("asistencia").update({ recorded_by: null }).eq("recorded_by", targetUserId),
    adminClient.from("encuestas_participacion").update({ creada_por: null }).eq("creada_por", targetUserId),
    adminClient.from("justificativos_asistencia").update({ reviewed_by: null }).eq("reviewed_by", targetUserId),
  ]);

  // 6. Eliminar archivos físicos en Supabase Storage
  const [avatarsRemoved, comprobantesRemoved, justificativosRemoved] = await Promise.all([
    removeStoragePaths(adminClient, "avatars", avatarPaths),
    removeStoragePaths(adminClient, "comprobantes", comprobantePaths),
    removeStoragePaths(adminClient, "justificativos", justificativoPaths),
  ]);

  // 7. Eliminar perfil y usuario autenticado en Auth
  await adminClient.from("perfiles").delete().or(`id.eq.${targetUserId},user_id.eq.${targetUserId}`);

  const { error: deleteAuthErr } = await adminClient.auth.admin.deleteUser(targetUserId);
  if (deleteAuthErr) {
    console.error("[purgeUserDataAndStorage:deleteUser]", deleteAuthErr);
    throw new Error("No se pudo eliminar la credencial de acceso.");
  }

  return {
    deletedAlumnoIds: alumnoIds,
    deletedStorageFiles: {
      avatars: avatarsRemoved,
      comprobantes: comprobantesRemoved,
      justificativos: justificativosRemoved,
    },
  };
}
