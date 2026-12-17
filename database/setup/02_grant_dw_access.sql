SET ECHO ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

GRANT SELECT ON city TO supermarket_dw;
GRANT SELECT ON store TO supermarket_dw;
GRANT SELECT ON customer TO supermarket_dw;
GRANT SELECT ON employee TO supermarket_dw;
GRANT SELECT ON category TO supermarket_dw;
GRANT SELECT ON brand TO supermarket_dw;
GRANT SELECT ON unit_of_measure TO supermarket_dw;
GRANT SELECT ON product TO supermarket_dw;
GRANT SELECT ON sale TO supermarket_dw;
GRANT SELECT ON sale_item TO supermarket_dw;

PROMPT === DW READ ACCESS: GRANTED ===
