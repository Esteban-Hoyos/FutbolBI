USE Futbol_DWH;
GO

-- =========================================================
-- 0. PROCEDIMIENTO PARA CARGAR STAGE (CSV -> Raw -> Colombia)
-- =========================================================
CREATE OR ALTER PROCEDURE FutbolBI.sp_Cargar_Stage
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Filas INT = 0;

    -- 1. Carga cruda desde CSV (TRUNCATE + BULK INSERT)
    TRUNCATE TABLE Stage.clubs_raw;
    BULK INSERT Stage.clubs_raw
    FROM 'C:\Futbol_DWH\01_Data\clubs.csv'
    WITH (FORMAT = 'CSV', FIRSTROW = 2, CODEPAGE = '65001', ROWTERMINATOR = '0x0a');

    TRUNCATE TABLE Stage.players_raw;
    BULK INSERT Stage.players_raw
    FROM 'C:\Futbol_DWH\01_Data\players.csv'
    WITH (FORMAT = 'CSV', FIRSTROW = 2, CODEPAGE = '65001', ROWTERMINATOR = '0x0a');

    TRUNCATE TABLE Stage.player_valuations_raw;
    BULK INSERT Stage.player_valuations_raw
    FROM 'C:\Futbol_DWH\01_Data\player_valuations.csv'
    WITH (FORMAT = 'CSV', FIRSTROW = 2, CODEPAGE = '65001', ROWTERMINATOR = '0x0a');

    TRUNCATE TABLE Stage.appearances_raw;
    BULK INSERT Stage.appearances_raw
    FROM 'C:\Futbol_DWH\01_Data\appearances.csv'
    WITH (FORMAT = 'CSV', FIRSTROW = 2, CODEPAGE = '65001', ROWTERMINATOR = '0x0a');

    -- 2. Filtrado para Colombia (TRUNCATE + INSERT)
    TRUNCATE TABLE Stage.Clubes_Colombia;
    INSERT INTO Stage.Clubes_Colombia
    SELECT * FROM Stage.clubs_raw WHERE domestic_competition_id = 'COL1';
    SET @Filas = @@ROWCOUNT; -- Cuántas filas nuevas se insertaron

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Stage', 'Stage.Clubes_Colombia', @Filas);

    TRUNCATE TABLE Stage.Jugadores_Colombia;
    INSERT INTO Stage.Jugadores_Colombia
    SELECT * FROM Stage.players_raw
    WHERE current_club_id IN (SELECT club_id FROM Stage.Clubes_Colombia);
    SET @Filas = @@ROWCOUNT;

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Stage', 'Stage.Jugadores_Colombia', @Filas);

    TRUNCATE TABLE Stage.Valoraciones_Colombia;
    INSERT INTO Stage.Valoraciones_Colombia
    SELECT * FROM Stage.player_valuations_raw
    WHERE player_id IN (SELECT player_id FROM Stage.Jugadores_Colombia);
    SET @Filas = @@ROWCOUNT;

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Stage', 'Stage.Valoraciones_Colombia', @Filas);

    TRUNCATE TABLE Stage.Apariciones_Colombia;
    INSERT INTO Stage.Apariciones_Colombia
    SELECT A.*
    FROM Stage.appearances_raw A
    INNER JOIN Stage.Jugadores_Colombia J
        ON A.player_id = J.player_id;
    SET @Filas = @@ROWCOUNT;

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Stage', 'Stage.Apariciones_Colombia', @Filas);
END;
GO

-- =========================================================
-- 1. PROCEDIMIENTO PARA CARGAR TODAS LAS DIMENSIONES
--    (Incluye SCD Tipo 2 en DimClub + Auditoría)
-- =========================================================
CREATE OR ALTER PROCEDURE FutbolBI.sp_Cargar_Dimensiones
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Filas INT = 0;

    -- A. Cargar Clubes (SCD Tipo 2 - Conserva historial)
    UPDATE D
    SET D.valido = 0
    FROM FutbolBI.DimClub D
    INNER JOIN Stage.Clubes_Colombia S 
        ON D.BK_club_id = S.club_id    --Id club, filtrando por registros vigentes
    WHERE D.valido = 1
      AND (
          ISNULL(D.name, '') <> ISNULL(S.name, '') OR
          ISNULL(D.stadium_name, '') <> ISNULL(S.stadium_name, '') OR  -- Comparación DimClub y StageClubes
          ISNULL(D.coach_name, '') <> ISNULL(S.coach_name, '')
      );

    INSERT INTO FutbolBI.DimClub (BK_club_id, name, stadium_name, coach_name, valido, fecharegistro)
    SELECT DISTINCT S.club_id, S.name, S.stadium_name, S.coach_name, 1, GETDATE()
    FROM Stage.Clubes_Colombia S
    WHERE S.club_id IS NOT NULL
      AND NOT EXISTS (
          SELECT 1 
          FROM FutbolBI.DimClub D
          WHERE D.BK_club_id = S.club_id   -- Inserta si el club no tiene registro activo
            AND D.valido = 1
      );
    SET @Filas = @@ROWCOUNT;   --Filas nuevas que se insertaron

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Dimensiones', 'FutbolBI.DimClub', @Filas);

    -- B. Cargar Jugadores (SCD Tipo 1 - Solo inserta nuevos)
    INSERT INTO FutbolBI.DimJugador (BK_player_id, name, position, foot, date_of_birth, height_in_cm, country_of_citizenship)
    SELECT DISTINCT player_id, name, position, foot, date_of_birth, height_in_cm, country_of_citizenship 
    FROM Stage.Jugadores_Colombia
    WHERE player_id IS NOT NULL    --Descarta que no tenga identificador válido
      AND player_id NOT IN (SELECT BK_player_id FROM FutbolBI.DimJugador);  -- Jugadores cuyo id no esté registrado
    SET @Filas = @@ROWCOUNT;

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Dimensiones', 'FutbolBI.DimJugador', @Filas);

    -- C. Actualizar Calendario (DimFecha)
    DECLARE @FechaMinima DATE = (SELECT MIN(date) FROM Stage.Valoraciones_Colombia);
    DECLARE @FechaMaxima DATE = (SELECT MAX(date) FROM Stage.Valoraciones_Colombia);
    SET @Filas = 0;

    WHILE @FechaMinima <= @FechaMaxima
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM FutbolBI.DimFecha WHERE SK_Fecha = CONVERT(INT, FORMAT(@FechaMinima, 'yyyyMMdd')))
        BEGIN
            INSERT INTO FutbolBI.DimFecha (SK_Fecha, fecha, anio, mes, dia, nombre_dia, nombre_mes)
            VALUES (
                CONVERT(INT, FORMAT(@FechaMinima, 'yyyyMMdd')),
                @FechaMinima, YEAR(@FechaMinima), MONTH(@FechaMinima), DAY(@FechaMinima),
                DATENAME(WEEKDAY, @FechaMinima), DATENAME(MONTH, @FechaMinima)
            );
            SET @Filas = @Filas + 1;
        END
        SET @FechaMinima = DATEADD(DAY, 1, @FechaMinima);
    END;

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Dimensiones', 'FutbolBI.DimFecha', @Filas);
END;
GO

-- =========================================================
-- 2. PROCEDIMIENTO PARA CARGAR TODAS LAS TABLAS DE HECHOS
--    (Carga incremental en FactValoraciones y FactPartidos)
-- =========================================================
CREATE OR ALTER PROCEDURE FutbolBI.sp_Cargar_Hechos
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Filas INT = 0;

    -- A. Carga incremental de FactValoraciones
    INSERT INTO FutbolBI.FactValoraciones (
        FSK_Jugador, FSK_Club, FSK_Fecha, 
        BK_player_id, BK_club_id, market_value_in_eur
    )
    SELECT 
        J.SK_Jugador, C.SK_Club, F.SK_Fecha, 
        V.player_id, V.current_club_id, V.market_value_in_eur
    FROM Stage.Valoraciones_Colombia V
    INNER JOIN FutbolBI.DimJugador J ON V.player_id = J.BK_player_id AND J.valido = 1
    INNER JOIN FutbolBI.DimClub C ON V.current_club_id = C.BK_club_id AND C.valido = 1
    INNER JOIN FutbolBI.DimFecha F ON V.date = F.fecha
    WHERE NOT EXISTS (   --Omite si ya existe
        SELECT 1   --
        FROM FutbolBI.FactValoraciones FV
        WHERE FV.FSK_Jugador = J.SK_Jugador  -- Filtro incremental
          AND FV.FSK_Fecha = F.SK_Fecha
    );
    SET @Filas = @@ROWCOUNT;

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Hechos', 'FutbolBI.FactValoraciones', @Filas);

    -- B. Carga incremental de FactPartidos
    INSERT INTO FutbolBI.FactPartidos (
        FSK_Jugador, FSK_Club, FSK_Fecha, 
        BK_player_id, BK_club_id, BK_appearance_id,
        minutes_played, goals, assists, yellow_cards, red_cards  -- métricas del partido
    )
    SELECT 
        J.SK_Jugador, ISNULL(C.SK_Club, -1), F.SK_Fecha, 
        A.player_id, A.player_club_id, A.appearance_id, 
        A.minutes_played, A.goals, A.assists, A.yellow_cards, A.red_cards
    FROM Stage.Apariciones_Colombia A
    INNER JOIN FutbolBI.DimJugador J ON A.player_id = J.BK_player_id AND J.valido = 1
    INNER JOIN FutbolBI.DimFecha F ON A.date = F.fecha
    LEFT JOIN FutbolBI.DimClub C ON A.player_club_id = C.BK_club_id AND C.valido = 1
    WHERE NOT EXISTS (
        SELECT 1 
        FROM FutbolBI.FactPartidos FP
        WHERE FP.BK_appearance_id = A.appearance_id --Id aparición
    );
    SET @Filas = @@ROWCOUNT;

    INSERT INTO FutbolBI.Control_Cargas (Nombre_Procedimiento, Tabla_Destino, Registros_Afectados)
    VALUES ('sp_Cargar_Hechos', 'FutbolBI.FactPartidos', @Filas);
END;
GO


SELECT * FROM FutbolBI.Control_Cargas ORDER BY ID_Carga DESC;