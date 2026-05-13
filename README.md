# Meter-Inventory-Summary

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
