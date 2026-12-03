SELECT TABLE_NAME, COUNT(*) AS Cantidad_Columnas
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'Stage'  --- Inspección inicial, cantidad de columnas
GROUP BY TABLE_NAME
ORDER BY TABLE_NAME;

USE Futbol_DWH;
GO

-- Clonar estructura vacía (TOP 0) para las 3 tablas raw faltantes
SELECT TOP 0 * INTO Stage.clubs_raw FROM Stage.Clubes_Colombia;
SELECT TOP 0 * INTO Stage.players_raw FROM Stage.Jugadores_Colombia;
SELECT TOP 0 * INTO Stage.player_valuations_raw FROM Stage.Valoraciones_Colombia;
GO

TRUNCATE TABLE Stage.clubs_raw;

BULK INSERT Stage.clubs_raw
FROM 'C:\Futbol_DWH\01_Data\clubs.csv'
WITH (
    FORMAT = 'CSV',
    FIRSTROW = 2,
    CODEPAGE = '65001',
    ROWTERMINATOR = '0x0a'
);


-- 1. Cargar players.csv
TRUNCATE TABLE Stage.players_raw;
BULK INSERT Stage.players_raw
FROM 'C:\Futbol_DWH\01_Data\players.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, CODEPAGE = '65001', ROWTERMINATOR = '0x0a');

-- 2. Cargar player_valuations.csv
TRUNCATE TABLE Stage.player_valuations_raw;
BULK INSERT Stage.player_valuations_raw
FROM 'C:\Futbol_DWH\01_Data\player_valuations.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, CODEPAGE = '65001', ROWTERMINATOR = '0x0a');

-- 3. Cargar appearances.csv
TRUNCATE TABLE Stage.appearances_raw;
BULK INSERT Stage.appearances_raw
FROM 'C:\Futbol_DWH\01_Data\appearances.csv'
WITH (FORMAT = 'CSV', FIRSTROW = 2, CODEPAGE = '65001', ROWTERMINATOR = '0x0a');



