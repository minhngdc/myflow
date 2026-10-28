"""Report presence only, never credential values or arbitrary exception text."""
import os
from psycopg.conninfo import conninfo_to_dict

def check():
    result={key:bool(os.getenv(key)) for key in ['DATABASE_URL','JWT_SECRET','RENDER','TEST_DATABASE_URL']}
    value=os.getenv('DATABASE_URL')
    if value:
        try:
            cfg=conninfo_to_dict(value)
            result['database_host_class']='loopback' if cfg.get('host') in ('localhost','127.0.0.1','::1') else 'remote'
            result['database_ssl_explicit']=cfg.get('sslmode') in ('require','verify-ca','verify-full')
        except Exception:result['database_url_valid']=False
    result['legacy_db_vars_present']=any(os.getenv(k) for k in ['DB_HOST','DB_USER','DB_PASSWORD','DB_NAME'])
    return result
if __name__=='__main__':
    import json
    print(json.dumps(check(),indent=2))
