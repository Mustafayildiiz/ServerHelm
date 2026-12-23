-- name: CreateMetricSample :exec
-- A sample that is already stored stays as it is, because agents repeat requests whose
-- answer got lost.
INSERT INTO metric_samples (server_id, ts, received_at, cpu_pct, mem_pct, disk_pct, temp_c, net_rx_bps, net_tx_bps)
VALUES (@server_id, @ts, @received_at, @cpu_pct, @mem_pct, @disk_pct, @temp_c, @net_rx_bps, @net_tx_bps)
ON CONFLICT (server_id, ts) DO NOTHING;

-- name: ListServersWithSamplesSince :many
SELECT s.id
FROM servers s
WHERE EXISTS (SELECT 1 FROM metric_samples m WHERE m.server_id = s.id AND m.ts >= @since)
ORDER BY s.id;

-- name: ListMetricPoints :many
-- One point per bucket that has data: from the hourly rollups up to samples_from, and
-- from the samples after it.
SELECT r.bucket_start, r.cpu_avg, r.cpu_max, r.mem_avg, r.mem_max, r.disk_max, r.temp_max
FROM metric_rollups r
WHERE r.server_id = @server_id AND r.bucket_start >= @rollups_from AND r.bucket_start < @samples_from
UNION ALL
SELECT date_bin(make_interval(secs => @bucket_seconds::int), m.ts, 'epoch'),
       avg(m.cpu_pct)::real, max(m.cpu_pct), avg(m.mem_pct)::real, max(m.mem_pct), max(m.disk_pct), max(m.temp_c)
FROM metric_samples m
WHERE m.server_id = @server_id AND m.ts >= @samples_from
GROUP BY 1
ORDER BY 1;
