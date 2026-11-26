-- El primer arranque de la función puede superar el timeout de pg_net (5 s).
-- Mantener el endpoint y el secreto de Vault configurados en esta instalación.
select cron.alter_job(job_id := jobid, command := replace(command, 'body :=', 'timeout_milliseconds := 90000, body :='))
from cron.job where jobname='squadra-recordatorios' and command not like '%timeout_milliseconds%';
