-- Day 115: Data Pipelines for Analysts
-- Idempotent event ingestion with a persisted checkpoint and incremental read.
CREATE SCHEMA IF NOT EXISTS day_115_data_pipelines_for_analysts;
SET search_path TO day_115_data_pipelines_for_analysts,public;

CREATE TABLE IF NOT EXISTS raw_events(
  event_id INTEGER PRIMARY KEY,
  event_time_index INTEGER NOT NULL,
  customer_id INTEGER NOT NULL,
  amount NUMERIC(14,2) NOT NULL CHECK(amount>=0),
  batch_number INTEGER NOT NULL,
  ingested_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS pipeline_checkpoint(
  pipeline_name TEXT PRIMARY KEY,
  last_event_id INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO pipeline_checkpoint(pipeline_name,last_event_id)
VALUES('customer_activity',0) ON CONFLICT(pipeline_name) DO NOTHING;

-- The primary key makes repeat delivery safe. A production ingestion process
-- should log the number of rows skipped by ON CONFLICT.
INSERT INTO raw_events(event_id,event_time_index,customer_id,amount,batch_number) VALUES
(1,1,501,120,1),
(2,2,502,85,1),
(3,3,501,40,1),
(4,4,503,160,1),
(5,5,502,95,2),
(6,6,504,0,2),
(7,7,505,210,2),
(8,8,506,75,2),
(9,9,507,115,3),
(10,10,508,130,3),
(11,11,509,65,3),
(12,12,510,190,3)
ON CONFLICT(event_id) DO NOTHING;

-- Incremental consumer reads only records beyond the stored watermark.
SELECT e.* FROM raw_events e
CROSS JOIN pipeline_checkpoint c
WHERE c.pipeline_name='customer_activity' AND e.event_id>c.last_event_id
ORDER BY e.event_id;

-- Advance the checkpoint only after the target transaction succeeds.
UPDATE pipeline_checkpoint
SET last_event_id=(SELECT COALESCE(MAX(event_id),last_event_id) FROM raw_events),
    updated_at=CURRENT_TIMESTAMP
WHERE pipeline_name='customer_activity';

-- Replay is idempotent because the source event key is unique.
INSERT INTO raw_events(event_id,event_time_index,customer_id,amount,batch_number)
VALUES (1,1,501,120,1)
ON CONFLICT(event_id) DO NOTHING;

SELECT * FROM pipeline_checkpoint;
SELECT COUNT(*) loaded_events,MAX(event_id) max_event_id,SUM(amount) loaded_amount
FROM raw_events;
SELECT COUNT(*) duplicate_keys FROM (
  SELECT event_id FROM raw_events GROUP BY event_id HAVING COUNT(*)>1
) d;
