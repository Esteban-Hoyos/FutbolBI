-- =====================================================================
-- PRUEBA 1: SCD TIPO 2 EN DIMCLUB 
-- 
-- =====================================================================
-- 1. Consultar la dimensión para ver las 2 versiones del club (la vieja en 0 y la nueva en 1)
SELECT SK_Club, BK_club_id, name, coach_name, stadium_name, valido, fecharegistro
FROM FutbolBI.DimClub
WHERE BK_club_id = 2352  
ORDER BY SK_Club ASC;

-- 2. Consultar el historial en la auditoría
SELECT TOP 5 * 
FROM FutbolBI.Control_Cargas
ORDER BY ID_Carga DESC;

-- =====================================================================
-- PRUEBA 2: CARGA INCREMENTAL EN FACTPARTIDOS
-- =====================================================================

-- 3. Insertar un partido ficticio en Stage 
INSERT INTO Stage.Apariciones_Colombia (
    appearance_id, player_id, player_club_id, [date],
    minutes_played, goals, assists, yellow_cards, red_cards
)
VALUES (
    '9999999_37934', 37934, 2352, '2026-06-04',
    90, 2, 1, 0, 0
);
-- 4. PRIMERA EJECUCIÓN: debe insertar el registro nuevo 
EXEC FutbolBI.sp_Cargar_Hechos;

SELECT TOP 2 *
FROM FutbolBI.Control_Cargas
WHERE Tabla_Destino = 'FutbolBI.FactPartidos'
ORDER BY ID_Carga DESC;

-- 5. SEGUNDA EJECUCIÓN 
EXEC FutbolBI.sp_Cargar_Hechos;

SELECT TOP 2 *
FROM FutbolBI.Control_Cargas
WHERE Tabla_Destino = 'FutbolBI.FactPartidos'
ORDER BY ID_Carga DESC;




