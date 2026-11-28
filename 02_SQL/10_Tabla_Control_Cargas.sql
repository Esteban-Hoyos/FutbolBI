USE Futbol_DWH;
GO

CREATE TABLE FutbolBI.Control_Cargas (
    ID_Carga INT IDENTITY(1,1) PRIMARY KEY,
    Nombre_Procedimiento VARCHAR(100) NOT NULL,
    Tabla_Destino VARCHAR(100) NOT NULL,
    Fecha_Ejecucion DATETIME DEFAULT GETDATE(),
    Registros_Afectados INT NOT NULL,
    Estado VARCHAR(20) DEFAULT 'EXITOSO'
);
GO

-- Verificar que se creó vacía y lista
SELECT * FROM FutbolBI.Control_Cargas;