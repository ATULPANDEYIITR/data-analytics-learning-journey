-- Day 116: Advanced Analytics Architecture
-- Metadata catalog, lineage DAG, classification, and semantic health view.
CREATE SCHEMA IF NOT EXISTS day_116_advanced_analytics_architecture;
SET search_path TO day_116_advanced_analytics_architecture,public;

CREATE TABLE IF NOT EXISTS lineage_nodes(
  node_id TEXT PRIMARY KEY,
  layer_name TEXT NOT NULL,
  owner_team TEXT NOT NULL,
  classification_code INTEGER NOT NULL CHECK(classification_code BETWEEN 1 AND 3)
);
CREATE TABLE IF NOT EXISTS lineage_edges(
  upstream_id TEXT NOT NULL REFERENCES lineage_nodes(node_id),
  downstream_id TEXT NOT NULL REFERENCES lineage_nodes(node_id),
  PRIMARY KEY(upstream_id,downstream_id),
  CHECK(upstream_id<>downstream_id)
);
CREATE TABLE IF NOT EXISTS asset_health(
  asset_id INTEGER PRIMARY KEY,
  source_rows BIGINT NOT NULL CHECK(source_rows>=0),
  quality_score NUMERIC(5,2) NOT NULL CHECK(quality_score BETWEEN 0 AND 100),
  curated_rows BIGINT NOT NULL CHECK(curated_rows>=0),
  classification_code INTEGER NOT NULL CHECK(classification_code BETWEEN 1 AND 3)
);

INSERT INTO lineage_nodes VALUES
('source_ingestion','source','Data Platform',1),
('raw_lake','raw storage','Data Platform',2),
('curated_lake','curated storage','Analytics Engineering',2),
('warehouse','warehouse','Data Platform',2),
('semantic_model','semantic','BI Engineering',2),
('bi_dashboard','consumption','Business Intelligence',2),
('reverse_etl','activation','Operations Analytics',3)
ON CONFLICT(node_id) DO NOTHING;

INSERT INTO lineage_edges VALUES
('source_ingestion','raw_lake'),('raw_lake','curated_lake'),
('curated_lake','warehouse'),('warehouse','semantic_model'),
('semantic_model','bi_dashboard'),('semantic_model','reverse_etl')
ON CONFLICT DO NOTHING;

INSERT INTO asset_health VALUES
(1,10000,99.5,9800,1),
(2,6000,98,5900,2),
(3,4200,96.5,4100,2),
(4,3000,99,2960,1),
(5,8500,97.2,8320,3),
(6,2500,95,2400,2)
ON CONFLICT(asset_id) DO NOTHING;

-- Recursive traversal: list all downstream paths from the source node.
WITH RECURSIVE lineage(root_id,node_id,path,depth) AS (
  SELECT node_id,node_id,ARRAY[node_id],0
  FROM lineage_nodes WHERE node_id='source_ingestion'
  UNION ALL
  SELECT l.root_id,e.downstream_id,l.path||e.downstream_id,l.depth+1
  FROM lineage l JOIN lineage_edges e ON e.upstream_id=l.node_id
  WHERE NOT e.downstream_id=ANY(l.path)
)
SELECT root_id,node_id,path,depth FROM lineage ORDER BY depth,node_id;

-- Semantic health view: row retention is a simple operational indicator.
CREATE OR REPLACE VIEW semantic_asset_health AS
SELECT asset_id,source_rows,curated_rows,quality_score,classification_code,
       ROUND(100.0*curated_rows/NULLIF(source_rows,0),2) row_retention_percent
FROM asset_health;
SELECT * FROM semantic_asset_health ORDER BY asset_id;

-- Governance inventory; classification labels must map to a documented policy.
SELECT layer_name,classification_code,COUNT(*) asset_count
FROM lineage_nodes GROUP BY layer_name,classification_code ORDER BY layer_name;
