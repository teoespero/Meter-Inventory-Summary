/******************************************************************************
Author: Teo Espero (MCWD, IT ADMINISTRATOR)
Title: Meter Inventory Summary

Revision Date:
--------------
05/05/2026

Version History:
----------------
1.0   03/03/2026 Teo Espero    Initial working version
2.0   04/22/2026 Teo Espero    Added meter ranking logic
2.1   04/22/2026 Teo Espero    Added account selection logic
2.2   04/22/2026 Teo Espero    Fixed account/date mismatch issue
2.3   04/22/2026 Teo Espero    Implemented final account date lookup
2.4   04/22/2026 Teo Espero    Added future account logic
2.5   04/22/2026 Teo Espero    Standardized ZIP code
2.6   04/22/2026 Teo Espero    Added active meter flag
2.7   04/22/2026 Teo Espero    Added exclusion rule
2.8   04/22/2026 Teo Espero    Added filtering parameters
2.9   04/22/2026 Teo Espero    Added Lot and Address filters
3.0   04/22/2026 Teo Espero    Added tax_lot to output
3.1   04/22/2026 Teo Espero    Added expanded flexible filters and examples
3.2   05/05/2026 Teo Espero    Added route_no from ub_meter_con to final output
3.3   05/05/2026 Teo Espero    Added AMI classification based on meter model
3.4   05/05/2026 Teo Espero    Added Recycled Water flag from lot.misc_17 and lot.description
3.5   05/05/2026 Teo Espero    Added Route No and Recycled Water filters

Description:
------------
This query returns one meter inventory record per lot using lot, account, meter,
and device information from Springbrook.

Business Rules:
---------------
- Cost Center is derived from Boundary:
    FO = Ord Community
    all others = Marina
- Route No is sourced from ub_meter_con for the selected best-ranked meter
- Recycled Water:
    TRUE if lot.misc_17 or lot.description contains 'recycled water'
    FALSE otherwise
- AMI Classification:
    If Meter Model contains 'MMA' = AMI
    Otherwise = Non-AMI
- Best meter is selected using ranking logic
- Latest account is selected based on status and reporting date
- ZIP code is standardized to 5 digits
- Sewer, hydrant, and deleted service addresses are excluded
- tax_lot is included in the final output

Main Output Columns:
--------------------
- Cost Center
- Boundary
- ST Category
- Unit Type
- Additional Category
- Subdivision
- Connection Type
- Recycled Water
- Lot no
- Tax No
- Route No
- Service Address
- City
- State
- Zip Code
- First Connection Date
- Latest Account
- Latest Account Start Date
- Latest Account End Date
- Meter Install Date
- Meter Serial Number
- Meter Manufacturer
- Meter Model
- AMI Type
- Meter Size
- Meter Type
******************************************************************************/

SET NOCOUNT ON;

DECLARE @AsOfDate DATE = '2026-04-30';

-------------------------------------------------------------------------------
-- FILTER PARAMETERS
-- Use 'ALL' or blank to show all rows.
-- Multiple values may be comma-separated.
-- Wildcards may be entered as * and will be converted to %.
-------------------------------------------------------------------------------
DECLARE @FilterCostCenter         VARCHAR(MAX) = 'ALL';
DECLARE @FilterBoundary           VARCHAR(MAX) = 'ALL';
DECLARE @FilterSTCategory         VARCHAR(MAX) = 'ALL';
DECLARE @FilterUnitType           VARCHAR(MAX) = 'ALL';
DECLARE @FilterAdditionalCategory VARCHAR(MAX) = 'ALL';
DECLARE @FilterSubdivision        VARCHAR(MAX) = 'ALL';
DECLARE @FilterConnectionType     VARCHAR(MAX) = 'ALL';
DECLARE @FilterLotNo              VARCHAR(MAX) = 'ALL';
DECLARE @FilterRouteNo            VARCHAR(MAX) = 'ALL';
DECLARE @FilterServiceAddress     VARCHAR(MAX) = 'ALL';
DECLARE @FilterLatestAccount      VARCHAR(MAX) = 'ALL';
DECLARE @FilterMeterSize          VARCHAR(MAX) = 'ALL';
DECLARE @FilterRecycledWater      VARCHAR(MAX) = 'ALL'; -- TRUE, FALSE, or ALL

WITH

-------------------------------------------------------------------------------
-- STEP 0: NORMALIZE FILTER INPUTS
-------------------------------------------------------------------------------
CostCenterFilter AS (
    SELECT UPPER(LTRIM(RTRIM(value))) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterCostCenter, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
BoundaryFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterBoundary, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
STCategoryFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterSTCategory, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
UnitTypeFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterUnitType, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
AdditionalCategoryFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterAdditionalCategory, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
SubdivisionFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterSubdivision, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
ConnectionTypeFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterConnectionType, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
LotNoFilter AS (
    SELECT LTRIM(RTRIM(value)) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterLotNo, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
RouteNoFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterRouteNo, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
ServiceAddressFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterServiceAddress, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
LatestAccountFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterLatestAccount, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
MeterSizeFilter AS (
    SELECT UPPER(REPLACE(LTRIM(RTRIM(value)), '*', '%')) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterMeterSize, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),
RecycledWaterFilter AS (
    SELECT UPPER(LTRIM(RTRIM(value))) AS filter_value
    FROM STRING_SPLIT(COALESCE(@FilterRecycledWater, ''), ',')
    WHERE LTRIM(RTRIM(value)) <> ''
),

-------------------------------------------------------------------------------
-- STEP 1: LOT / ADDRESS DATA
-------------------------------------------------------------------------------
AddressMatch AS (
    SELECT
        l.lot_no,
        l.tax_lot,
        l.misc_1  AS Boundary,
        l.misc_2  AS st_category,
        l.misc_5  AS Subdivision,
        l.misc_14 AS UnitType,
        l.misc_15 AS Additional_Category,
        l.misc_16 AS ConnectionType,
        l.misc_17 AS Misc17,
        l.[description] AS LotDescription,

        LTRIM(RTRIM(
            COALESCE(CAST(l.street_number AS VARCHAR(20)), '') + ' ' +
            COALESCE(l.street_directional, '') + ' ' +
            COALESCE(l.street_name, '') +
            CASE
                WHEN l.addr_2 IS NOT NULL AND LTRIM(RTRIM(l.addr_2)) <> ''
                    THEN ' ' + l.addr_2
                ELSE ''
            END
        )) AS service_address,

        l.city,
        l.state,

        CASE
            WHEN l.zip IS NULL OR LTRIM(RTRIM(CAST(l.zip AS VARCHAR(20)))) = '' THEN NULL
            ELSE RIGHT(
                '00000' +
                LEFT(
                    REPLACE(REPLACE(LTRIM(RTRIM(CAST(l.zip AS VARCHAR(20)))), '-', ''), ' ', ''),
                    5
                ),
            5)
        END AS zip
    FROM Springbrook0.dbo.lot l
),

-------------------------------------------------------------------------------
-- STEP 2: FIRST CONNECTION DATE
-------------------------------------------------------------------------------
FirstConnection AS (
    SELECT
        um.lot_no,
        MIN(um.connect_date) AS first_connection_date
    FROM Springbrook0.dbo.ub_master um
    WHERE um.lot_no IS NOT NULL
    GROUP BY um.lot_no
),

-------------------------------------------------------------------------------
-- STEP 3: RANK METERS
-------------------------------------------------------------------------------
RankedMeters AS (
    SELECT
        mc.lot_no,
        mc.ub_meter_con_id,
        mc.ub_device_id,
        mc.route_no,
        mc.install_date,
        mc.remove_date,
        mc.con_status,
        mc.location,
        mc.service_point,

        CASE
            WHEN mc.install_date <= @AsOfDate
                 AND (mc.remove_date IS NULL OR mc.remove_date > @AsOfDate)
                 AND mc.con_status = 'Active' THEN 1
            WHEN mc.con_status = 'Active' THEN 2
            WHEN mc.remove_date IS NULL OR mc.remove_date > @AsOfDate THEN 3
            ELSE 4
        END AS meter_rank,

        ROW_NUMBER() OVER (
            PARTITION BY mc.lot_no
            ORDER BY
                CASE
                    WHEN mc.install_date <= @AsOfDate
                         AND (mc.remove_date IS NULL OR mc.remove_date > @AsOfDate)
                         AND mc.con_status = 'Active' THEN 1
                    WHEN mc.con_status = 'Active' THEN 2
                    WHEN mc.remove_date IS NULL OR mc.remove_date > @AsOfDate THEN 3
                    ELSE 4
                END,
                mc.ub_meter_con_id DESC
        ) AS rn
    FROM Springbrook0.dbo.ub_meter_con mc
    INNER JOIN Springbrook0.dbo.ub_device ud
        ON mc.ub_device_id = ud.ub_device_id
    WHERE mc.lot_no IS NOT NULL
      AND mc.ub_meter_con_id IS NOT NULL
      AND mc.install_date <= @AsOfDate
      AND (mc.remove_date IS NULL OR mc.remove_date > @AsOfDate)
      AND ISNULL(ud.serial_no, '') NOT LIKE '%-S%'
      AND UPPER(ISNULL(ud.serial_no, '')) NOT LIKE '%HYDRANT%'
),

-------------------------------------------------------------------------------
-- STEP 4: BEST METER PER LOT
-------------------------------------------------------------------------------
LatestMeter AS (
    SELECT
        rm.lot_no,
        rm.ub_meter_con_id,
        rm.ub_device_id,
        rm.route_no,
        rm.install_date,
        rm.location,
        rm.service_point,
        rm.meter_rank,
        rm.con_status,

        CASE
            WHEN rm.con_status = 'Active'
             AND rm.install_date <= @AsOfDate
             AND (rm.remove_date IS NULL OR rm.remove_date > @AsOfDate)
            THEN 1 ELSE 0
        END AS is_active_meter
    FROM RankedMeters rm
    WHERE rm.rn = 1
),

-------------------------------------------------------------------------------
-- STEP 5: DETERMINE THE ACCOUNT TO DISPLAY
-------------------------------------------------------------------------------
SelectedAccount AS (
    SELECT
        am.lot_no,
        sel.display_account_no
    FROM AddressMatch am
    OUTER APPLY (
        SELECT TOP 1
            chosen.display_account_no
        FROM (
            SELECT
                RIGHT('000000' + CAST(um.cust_no AS VARCHAR(6)), 6) + '-' +
                RIGHT('000' + CAST(um.cust_sequence AS VARCHAR(3)), 3) AS display_account_no,
                1 AS priority_order,
                um.ub_master_id
            FROM Springbrook0.dbo.ub_master um
            WHERE um.lot_no = am.lot_no
              AND UPPER(LTRIM(RTRIM(um.acct_status))) = 'ACTIVE'
              AND um.connect_date <= @AsOfDate
              AND (
                    um.final_date IS NULL
                    OR um.final_date > @AsOfDate
                  )

            UNION ALL

            SELECT
                RIGHT('000000' + CAST(um.cust_no AS VARCHAR(6)), 6) + '-' +
                RIGHT('000' + CAST(um.cust_sequence AS VARCHAR(3)), 3) AS display_account_no,
                2 AS priority_order,
                um.ub_master_id
            FROM Springbrook0.dbo.ub_master um
            WHERE um.lot_no = am.lot_no
              AND um.connect_date <= @AsOfDate
        ) chosen
        ORDER BY
            chosen.priority_order,
            chosen.ub_master_id DESC
    ) sel
),

-------------------------------------------------------------------------------
-- STEP 6: FINAL DATA WITH ALL REPORT FIELDS
-------------------------------------------------------------------------------
FinalData AS (
    SELECT
        CASE
            WHEN UPPER(ISNULL(am.Boundary, '')) LIKE '%FO%' THEN 'Ord Community'
            ELSE 'Marina'
        END AS [Cost Center],

        am.Boundary AS [Boundary],
        am.st_category AS [ST Category],
        am.UnitType AS [Unit Type],
        am.Additional_Category AS [Additional Category],
        am.Subdivision AS [Subdivision],
        am.ConnectionType AS [Connection Type],

        CASE
            WHEN UPPER(ISNULL(am.Misc17, '')) LIKE '%RECYCLED WATER%'
              OR UPPER(ISNULL(am.LotDescription, '')) LIKE '%RECYCLED WATER%'
            THEN 'TRUE'
            ELSE 'FALSE'
        END AS [Recycled Water],

        am.lot_no AS [Lot no],
        am.tax_lot AS [Tax No],
        lm.route_no AS [Route No],
        am.service_address AS [Service Address],
        am.city AS [City],
        am.state AS [State],
        am.zip AS [Zip Code],

        CONVERT(VARCHAR(10), fc.first_connection_date, 101) AS [First Connection Date],

        CASE
            WHEN acct_dates.final_date IS NOT NULL
                 AND acct_dates.final_date <= @AsOfDate
                 AND future_acct.future_account_no IS NOT NULL
                THEN future_acct.future_account_no
            ELSE sa.display_account_no
        END AS [Latest Account],

        CONVERT(VARCHAR(10),
            CASE
                WHEN acct_dates.final_date IS NOT NULL
                     AND acct_dates.final_date <= @AsOfDate
                     AND future_acct.future_connect_date IS NOT NULL
                    THEN future_acct.future_connect_date
                ELSE acct_dates.connect_date
            END
        , 101) AS [Latest Account Start Date],

        CONVERT(VARCHAR(10),
            CASE
                WHEN acct_dates.final_date IS NOT NULL
                     AND acct_dates.final_date <= @AsOfDate
                     AND future_acct.future_connect_date IS NOT NULL
                    THEN future_acct.future_final_date
                ELSE acct_dates.final_date
            END
        , 101) AS [Latest Account End Date],

        CONVERT(VARCHAR(10), lm.install_date, 101) AS [Meter Install Date],
        ud.serial_no AS [Meter Serial Number],
        udt.manufacturer AS [Meter Manufacturer],
        udt.model_no AS [Meter Model],

        CASE
            WHEN UPPER(ISNULL(udt.model_no, '')) LIKE '%MMA%' THEN 'AMI'
            ELSE 'Non-AMI'
        END AS [Meter Type],

        udt.device_size AS [Meter Size]

    FROM AddressMatch am
    INNER JOIN LatestMeter lm
        ON am.lot_no = lm.lot_no
    LEFT JOIN SelectedAccount sa
        ON am.lot_no = sa.lot_no

    OUTER APPLY (
        SELECT TOP 1
            um.connect_date,
            um.final_date,
            um.ub_master_id
        FROM Springbrook0.dbo.ub_master um
        WHERE RIGHT('000000' + CAST(um.cust_no AS VARCHAR(6)), 6) + '-' +
              RIGHT('000' + CAST(um.cust_sequence AS VARCHAR(3)), 3) = sa.display_account_no
          AND um.lot_no = am.lot_no
        ORDER BY um.ub_master_id DESC
    ) acct_dates

    OUTER APPLY (
        SELECT TOP 1
            RIGHT('000000' + CAST(um.cust_no AS VARCHAR(6)), 6) + '-' +
            RIGHT('000' + CAST(um.cust_sequence AS VARCHAR(3)), 3) AS future_account_no,
            um.connect_date AS future_connect_date,
            um.final_date AS future_final_date,
            um.ub_master_id
        FROM Springbrook0.dbo.ub_master um
        WHERE um.lot_no = am.lot_no
          AND um.connect_date > @AsOfDate
        ORDER BY um.ub_master_id DESC
    ) future_acct

    LEFT JOIN FirstConnection fc
        ON am.lot_no = fc.lot_no
    LEFT JOIN Springbrook0.dbo.ub_device ud
        ON lm.ub_device_id = ud.ub_device_id
    LEFT JOIN Springbrook0.dbo.ub_device_type udt
        ON ud.ub_device_type_id = udt.ub_device_type_id

    WHERE
        UPPER(ISNULL(am.service_address, '')) NOT LIKE '%SEWER%'
        AND UPPER(ISNULL(am.service_address, '')) NOT LIKE '%HYDRANT%'
        AND UPPER(ISNULL(am.service_address, '')) NOT LIKE '%DELETED%'
)

-------------------------------------------------------------------------------
-- FINAL RESULT WITH FLEXIBLE FILTERS
-------------------------------------------------------------------------------
SELECT *
FROM FinalData fd
WHERE
    (
        @FilterCostCenter IS NULL
        OR LTRIM(RTRIM(@FilterCostCenter)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterCostCenter))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM CostCenterFilter f
            WHERE UPPER(ISNULL(fd.[Cost Center], '')) = f.filter_value
        )
    )
    AND (
        @FilterBoundary IS NULL
        OR LTRIM(RTRIM(@FilterBoundary)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterBoundary))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM BoundaryFilter f
            WHERE UPPER(ISNULL(fd.[Boundary], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterSTCategory IS NULL
        OR LTRIM(RTRIM(@FilterSTCategory)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterSTCategory))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM STCategoryFilter f
            WHERE UPPER(ISNULL(fd.[ST Category], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterUnitType IS NULL
        OR LTRIM(RTRIM(@FilterUnitType)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterUnitType))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM UnitTypeFilter f
            WHERE UPPER(ISNULL(fd.[Unit Type], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterAdditionalCategory IS NULL
        OR LTRIM(RTRIM(@FilterAdditionalCategory)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterAdditionalCategory))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM AdditionalCategoryFilter f
            WHERE UPPER(ISNULL(fd.[Additional Category], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterSubdivision IS NULL
        OR LTRIM(RTRIM(@FilterSubdivision)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterSubdivision))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM SubdivisionFilter f
            WHERE UPPER(ISNULL(fd.[Subdivision], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterConnectionType IS NULL
        OR LTRIM(RTRIM(@FilterConnectionType)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterConnectionType))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM ConnectionTypeFilter f
            WHERE UPPER(ISNULL(fd.[Connection Type], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterLotNo IS NULL
        OR LTRIM(RTRIM(@FilterLotNo)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterLotNo))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM LotNoFilter f
            WHERE CAST(fd.[Lot no] AS VARCHAR(100)) = f.filter_value
        )
    )
    AND (
        @FilterRouteNo IS NULL
        OR LTRIM(RTRIM(@FilterRouteNo)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterRouteNo))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM RouteNoFilter f
            WHERE UPPER(ISNULL(CAST(fd.[Route No] AS VARCHAR(100)), '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterServiceAddress IS NULL
        OR LTRIM(RTRIM(@FilterServiceAddress)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterServiceAddress))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM ServiceAddressFilter f
            WHERE UPPER(ISNULL(fd.[Service Address], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterLatestAccount IS NULL
        OR LTRIM(RTRIM(@FilterLatestAccount)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterLatestAccount))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM LatestAccountFilter f
            WHERE UPPER(ISNULL(fd.[Latest Account], '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterMeterSize IS NULL
        OR LTRIM(RTRIM(@FilterMeterSize)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterMeterSize))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM MeterSizeFilter f
            WHERE UPPER(ISNULL(CAST(fd.[Meter Size] AS VARCHAR(100)), '')) LIKE f.filter_value
        )
    )
    AND (
        @FilterRecycledWater IS NULL
        OR LTRIM(RTRIM(@FilterRecycledWater)) = ''
        OR UPPER(LTRIM(RTRIM(@FilterRecycledWater))) = 'ALL'
        OR EXISTS (
            SELECT 1
            FROM RecycledWaterFilter f
            WHERE UPPER(ISNULL(fd.[Recycled Water], '')) = f.filter_value
        )
    )

ORDER BY
    [Cost Center],
    [ST Category],
    [Route No],
    [Lot no],
    [Service Address];

/****
EOF

This is fun until you realize your code is technically correct, the data you
have is technically messy, and somehow both are now your problem. :)
****/