USE Futbol_DWH;
GO

ALTER PROCEDURE [FutbolBI].[sp_Cargar_Stage]
AS
BEGIN
    SET NOCOUNT ON;

    -- ========================================================
    -- 1. CARGA CRUDA DESDE CSV (TRUNCATE + BULK INSERT)
    -- ========================================================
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

    -- ========================================================
    -- 2. FILTRADO PARA COLOMBIA (TRUNCATE + INSERT)
    -- ========================================================
    TRUNCATE TABLE Stage.Clubes_Colombia;
    INSERT INTO Stage.Clubes_Colombia
    SELECT *
    FROM Stage.clubs_raw
    WHERE domestic_competition_id = 'COL1';

    TRUNCATE TABLE Stage.Jugadores_Colombia;
    INSERT INTO Stage.Jugadores_Colombia
    SELECT *
    FROM Stage.players_raw
    WHERE current_club_id IN (SELECT club_id FROM Stage.Clubes_Colombia);

    TRUNCATE TABLE Stage.Valoraciones_Colombia;
    INSERT INTO Stage.Valoraciones_Colombia
    SELECT *
    FROM Stage.player_valuations_raw
    WHERE player_id IN (SELECT player_id FROM Stage.Jugadores_Colombia);

    TRUNCATE TABLE Stage.Apariciones_Colombia;
    INSERT INTO Stage.Apariciones_Colombia
    SELECT A.*
    FROM Stage.appearances_raw A
    INNER JOIN Stage.Jugadores_Colombia J
        ON A.player_id = J.player_id;
END;
GO

EXEC FutbolBI.sp_Cargar_Stage;