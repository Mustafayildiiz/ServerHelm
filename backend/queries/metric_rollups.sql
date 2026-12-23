-- name: RollUpMetrics :exec
-- Computes the hourly rows of a server again. since must be the start of an hour, or a
-- complete row would be replaced by one of a part of its samples.
INSERT INTO metric_rollups (server_id, bucket_start, sample_count, cpu_avg, cpu_max, mem_avg, mem_max, disk_max, temp_max)
SELECT m.server_id, date_bin('1 hour', m.ts, 'epoch') AS bucket,
       count(*), avg(m.cpu_pct), max(m.cpu_pct), avg(m.mem_pct), max(m.mem_pct), max(m.disk_pct), max(m.temp_c)
FROM metric_samples m
WHERE m.server_id = @server_id AND m.ts >= @since
GROUP BY m.server_id, bucket
ON CONFLICT (server_id, bucket_start) DO UPDATE
SET sample_count = excluded.sample_count, cpu_avg = excluded.cpu_avg, cpu_max = excluded.cpu_max,
    mem_avg = excluded.mem_avg, mem_max = excluded.mem_max, disk_max = excluded.disk_max, temp_max = excluded.temp_max;
