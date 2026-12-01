/// Constantes y contenido normativo oficial de cumplimiento legal,
/// privacidad, uso de Inteligencia Artificial y terceros para UMBRAL - IMMUJER.
abstract final class LegalComplianceConstants {
  static const String currentPrivacyPolicyVersion = '2026-12-01';
  static const String lastUpdatedLabel = '1 de diciembre de 2026';
  static const String organizationName = 'Instituto Municipal de la Mujer (IMMUJER)';
  static const String platformName = 'UMBRAL - IMMUJER';
  static const String aiProviderName = 'Google Gemini (gemini-2.5-flash)';
  static const String deletionConfirmationWord = 'ELIMINAR';

  static const List<LegalInfoSection> privacySections = [
    LegalInfoSection(
      id: 'responsable',
      title: '1. Responsable y Alcance de la Política',
      summary:
          'Esta Política de Privacidad regula el tratamiento de datos personales dentro de la aplicación móvil (Android) y plataforma web UMBRAL - IMMUJER, operada por el Instituto Municipal de la Mujer (IMMUJER) para la gestión académica, administrativa y de soporte de sus programas formativos.',
      bullets: [
        'Al registrarte, iniciar sesión o utilizar cualquiera de los módulos (Alumnos, Profesores, Coordinación, Inscripciones, Asistente Umby o Super Administración), aceptas las prácticas descritas en esta política.',
        'Puedes consultar esta política en cualquier momento desde la pantalla de inicio, inicio de sesión, registro y dentro de Mi Perfil.',
      ],
    ),
    LegalInfoSection(
      id: 'datos_recopilados',
      title: '2. Datos Personales y Operativos que Recopilamos',
      summary:
          'UMBRAL - IMMUJER recopila únicamente los datos necesarios para gestionar matrículas, asistencias, aportes de insumos, notificaciones y soporte técnico:',
      bullets: [
        'Identidad y contacto: Nombre completo, cédula de identidad o pasaporte, correo electrónico, número telefónico, rol institucional, estado de acceso y fotografía de perfil (avatar).',
        'Datos académicos y asistencia: Cursos inscritos, estado de matrícula, historial diario de asistencias o inasistencias, propuestas de temarios, motivos de justificativos médicos/personales y documentos adjuntos.',
        'Comprobantes de aportes prácticos: Respuestas de confirmación en encuestas de clase práctica, montos individuales calculados y capturas o archivos PDF de comprobantes de Pago Móvil.',
        'Soporte técnico, IA y telemetría: Consultas enviadas al asistente Umby, historial reciente de conversación en la sesión, módulo activo, estado de conectividad/Bluetooth, plataforma del dispositivo, token de notificaciones push (FCM), configuración de impresora térmica y registros de errores técnicos.',
        'Almacenamiento local en dispositivo: Caché offline de listados de asistencia (Hive) y preferencias visuales o de actualización (SharedPreferences).',
      ],
    ),
    LegalInfoSection(
      id: 'uso_ia',
      title: '3. Uso de Inteligencia Artificial (Asistente Umby)',
      summary:
          'La aplicación integra un asistente virtual denominado Umby impulsado por Inteligencia Artificial generativa externa ($aiProviderName) a través de Supabase Edge Functions.',
      bullets: [
        'Datos procesados por IA: Cuando envías una consulta a Umby, se remite el texto de tu pregunta, los últimos mensajes de esa conversación, tu rol institucional, el módulo actual y telemetría técnica básica (conectividad, estado de Bluetooth y error reciente si existe) para brindarte asistencia contextual.',
        'Modo de respaldo local: Si el proveedor de IA externo no está disponible, responde un manual interactivo local sin enviar datos a Google Gemini. Cada mensaje indica qué motor generó la respuesta.',
        'Limitaciones y uso responsable: Las respuestas generadas por IA son orientativas y no sustituyen disposiciones oficiales de Coordinación o IMMUJER. Evita introducir contraseñas, claves bancarias o datos sensibles innecesarios en el chat.',
      ],
    ),
    LegalInfoSection(
      id: 'derechos_eliminacion',
      title: '4. Derechos del Usuario, Retención y Eliminación Total',
      summary:
          'Conservamos tus datos mientras mantengas una relación académica o administrativa activa o hasta que solicites su eliminación.',
      bullets: [
        'Rectificación: Puedes editar tu nombre, correo, teléfono, cédula y foto de perfil en cualquier momento desde Mi Perfil.',
        'Autogestión de eliminación: Puedes eliminar permanentemente tu cuenta y todos tus datos personales desde Mi Perfil > Privacidad y Datos > "Eliminar mi cuenta y datos".',
        'Alcance del borrado efectivo: Al confirmar la eliminación, se borran de forma permanente tu credencial de acceso, perfil, registro de alumno/docente, inscripciones, asistencias, justificativos, respuestas de encuestas, historial del asistente IA, tickets, notificaciones vinculadas, logs de errores, consentimientos, archivos en Storage (avatares, comprobantes, justificativos) y el caché local del dispositivo.',
        'Solicitud fuera de la app: Si ya no tienes la app instalada, puedes ingresar a la versión web o solicitar la baja definitiva ante Coordinación / Super Administración de IMMUJER.',
      ],
    ),
  ];

  static const List<ThirdPartyDisclosure> thirdParties = [
    ThirdPartyDisclosure(
      name: 'Supabase (Supabase Inc.)',
      purpose:
          'Autenticación de usuarios, base de datos PostgreSQL con aislamiento Row Level Security (RLS), almacenamiento privado/público de archivos (Storage), presencia en tiempo real y Edge Functions.',
      dataShared:
          'Perfil, credenciales cifradas, registros académicos, comprobantes, justificativos, avatares, logs de soporte e historial del asistente.',
    ),
    ThirdPartyDisclosure(
      name: 'Google Gemini API (Google LLC)',
      purpose:
          'Generación de respuestas inteligentes de soporte técnico y guía operativa en el asistente Umby (modelo gemini-2.5-flash).',
      dataShared:
          'Consulta escrita por el usuario, últimos mensajes de la sesión actual, rol en la plataforma, módulo activo y estado técnico básico (red/Bluetooth/error reciente).',
    ),
    ThirdPartyDisclosure(
      name: 'Google Firebase / Cloud Messaging (Google LLC)',
      purpose:
          'Entrega de notificaciones push en segundo plano y en primer plano en dispositivos móviles.',
      dataShared:
          'Token de registro FCM del dispositivo y metadatos técnicos necesarios para enrutar la notificación.',
    ),
    ThirdPartyDisclosure(
      name: 'Google Fonts (Google LLC)',
      purpose:
          'Carga dinámica de tipografías de interfaz (Plus Jakarta Sans y Fira Code) desde fonts.googleapis.com y fonts.gstatic.com.',
      dataShared:
          'Dirección IP y cabeceras HTTP estándar del navegador o dispositivo al descargar los archivos tipográficos.',
    ),
    ThirdPartyDisclosure(
      name: 'GitHub (GitHub Inc.)',
      purpose:
          'Alojamiento de la aplicación web estática (GitHub Pages) y verificación/descarga de paquetes de actualización APK mediante GitHub Releases.',
      dataShared:
          'Peticiones HTTP estándar (dirección IP y agente de usuario) al consultar la versión pública o descargar el instalador.',
    ),
    ThirdPartyDisclosure(
      name: 'Servicios de Tasa Cambiaria BCV',
      purpose:
          'Consulta automatizada desde servidor (sync-bcv-rate) a bcv.org.ve, rates.dolarvzla.com y ve.dolarapi.com para mantener actualizada la tasa oficial de referencia.',
      dataShared:
          'Ningún dato personal de los usuarios; la consulta es ejecutada por el servidor de backend.',
    ),
  ];
}

class LegalInfoSection {
  final String id;
  final String title;
  final String summary;
  final List<String> bullets;

  const LegalInfoSection({
    required this.id,
    required this.title,
    required this.summary,
    required this.bullets,
  });
}

class ThirdPartyDisclosure {
  final String name;
  final String purpose;
  final String dataShared;

  const ThirdPartyDisclosure({
    required this.name,
    required this.purpose,
    required this.dataShared,
  });
}
