import logging
import os

from flask import Flask, abort, request, session
from flask_appbuilder.security.manager import AUTH_OAUTH
from superset.security import SupersetSecurityManager

PUBLIC_ROLE_LIKE = "Public"
SUPERSET_WEBSERVER_TIMEOUT = 300

AUTH_TYPE = AUTH_OAUTH

ENABLE_PROXY_FIX = True
PROXY_FIX_CONFIG = {"x_for": 1, "x_proto": 1, "x_host": 1, "x_port": 0, "x_prefix": 1}

CACHE_CONFIG = {
    "CACHE_TYPE": "RedisCache",
    "CACHE_DEFAULT_TIMEOUT": 300,
    "CACHE_KEY_PREFIX": "superset_",
    "CACHE_REDIS_URL": "unix:///run/redis-superset/redis.sock",
}

EXPLORE_FORM_DATA_CACHE_CONFIG = {
    **CACHE_CONFIG,
    "CACHE_KEY_PREFIX": "superset_explore_form",
}

FILTER_STATE_CACHE_CONFIG = {
    **CACHE_CONFIG,
    "CACHE_KEY_PREFIX": "superset_filter_",
}

DATA_CACHE_CONFIG = {
    **CACHE_CONFIG,
    "CACHE_KEY_PREFIX": "superset_data_",
}

OAUTH_PROVIDERS = [
    {
        "name": "tg",
        "token_key": "access_token",
        "icon": "fa-user-astronaut",
        "remote_app": {
            "client_id": os.environ["TG_OAUTH_CLIENT_ID"],
            "client_secret": os.environ["TG_OAUTH_CLIENT_SECRET"],
            "client_kwargs": {
                "scope": "user.linked_accounts user.groups.private",
            },
            "access_token_method": "POST",
            "access_token_params": {
                "client_id": os.environ["TG_OAUTH_CLIENT_ID"],
                "client_secret": os.environ["TG_OAUTH_CLIENT_SECRET"],
            },
            "api_base_url": "https://forums.tgstation13.org/app.php/tgapi/",
            "access_token_url": "https://forums.tgstation13.org/app.php/tgapi/oauth/token",
            "authorize_url": "https://forums.tgstation13.org/app.php/tgapi/oauth/auth",
        },
    }
]

AUTH_USER_REGISTRATION = True
AUTH_USER_REGISTRATION_ROLE = "Public"
AUTH_ROLES_SYNC_AT_LOGIN = True
PERMANENT_SESSION_LIFETIME = 3600

AUTH_ROLES_MAPPING = {
    "Feedback": ["Maintainer"],
    "Maintainer": ["Maintainer", "Limited Dataset Access"],
    "Host": ["Admin"],
}

FEATURE_FLAGS = {
    "DASHBOARD_RBAC": True,
}


class CustomSsoSecurityManager(SupersetSecurityManager):
    def oauth_user_info(self, provider, response=None):
        assert provider == "tg"

        me = self.appbuilder.sm.oauth_remotes[provider].get("user/me").json()
        logging.debug(f"user_data: {me}")

        role_keys = []
        group_ids = [group["group_id"] for group in me["groups"]]

        if 40 in group_ids:  # DB Operator
            role_keys.append("Host")
        elif 17 in group_ids:  # Maintainer
            role_keys.append("Maintainer")

        if len(role_keys) == 0:
            return {}

        # Users are found by this address, so the accounts made on
        # superset.moth.fans keep it.
        return {
            "name": me["username"],
            "email": f"{me['username']}@moth.fans",
            "first_name": me["username"],
            "last_name": "",
            "id": me["user_id"],
            "role_keys": role_keys,
        }


CUSTOM_SECURITY_MANAGER = CustomSsoSecurityManager


def FLASK_APP_MUTATOR(app: Flask) -> None:
    @app.before_request
    def block_force_updates():
        if session.get("_user_id") is not None:
            return

        force = request.args.get("force", None)
        if (force is not None and force != "") and "/data" in request.path:
            abort(403)
