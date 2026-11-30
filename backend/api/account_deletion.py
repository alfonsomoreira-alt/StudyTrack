"""Exclusão definitiva e retomável de contas Firebase do StudyTrack.

A autenticação usa o ID token Firebase, não o JWT da API: depois que o
registro SQL for excluído ainda será possível repetir uma operação interrompida.
Nunca procuramos contas SQL por e-mail para apagar dados de outra identidade.
"""

from datetime import datetime, timezone

from flask import jsonify, request

from api.firebase_identity import firebase_app, verificar_identidade


def registrar_exclusao_conta(app, supabase):
    @app.route("/api/auth/firebase/conta", methods=["DELETE"])
    def excluir_conta_firebase():
        from firebase_admin import auth, firestore

        cabecalho = request.headers.get("Authorization", "")
        partes = cabecalho.split()
        if len(partes) != 2 or partes[0].lower() != "bearer":
            return jsonify(erro="autenticação Firebase necessária"), 401
        id_token = partes[1]
        if not 20 <= len(id_token) <= 20000:
            return jsonify(erro="token Firebase inválido"), 401

        try:
            identidade = verificar_identidade(id_token)
        except (auth.InvalidIdTokenError, auth.ExpiredIdTokenError,
                auth.RevokedIdTokenError, auth.UserDisabledError,
                auth.UserNotFoundError, ValueError):
            return jsonify(erro="sessão Firebase inválida; entre novamente"), 401
        except Exception:
            app.logger.exception("Falha ao validar identidade para exclusão")
            return jsonify(erro="não foi possível validar a identidade"), 503

        uid = identidade.get("uid")
        autenticado_em = identidade.get("auth_time")
        agora = int(datetime.now(timezone.utc).timestamp())
        if not isinstance(uid, str) or not uid:
            return jsonify(erro="identidade Firebase inválida"), 401
        # A confirmação precisa seguir uma reautenticação recente no cliente.
        if type(autenticado_em) is not int or not 0 <= agora - autenticado_em <= 300:
            return jsonify(
                erro="confirme novamente sua identidade antes de excluir a conta",
                codigo="reautenticacao_necessaria",
            ), 401

        try:
            firebase = firebase_app()
            # Primeiro dados legados. Falhas impedem excluir a identidade,
            # permitindo repetir a operação com o mesmo usuário.
            origem = firestore.client(app=firebase).collection("usuarios").document(uid)
            firestore.client(app=firebase).recursive_delete(origem)

            # Somente o registro ligado ao UID verificado, NUNCA por e-mail.
            usuarios = (supabase.table("usuarios")
                        .select("id").eq("firebase_uid", uid).execute().data or [])
            for usuario in usuarios:
                resultado = supabase.rpc(
                    "excluir_conta_studytrack", {"p_usuario_id": usuario["id"]}
                ).execute().data
                if resultado is not True:
                    raise RuntimeError("a exclusão SQL não foi confirmada")

            restantes = (supabase.table("usuarios")
                         .select("id").eq("firebase_uid", uid).execute().data or [])
            if restantes:
                raise RuntimeError("o registro SQL ainda existe")

            # Firebase Auth é SEMPRE o último passo. Falhas anteriores não
            # deixam o usuário sem credencial para tentar novamente.
            auth.delete_user(uid, app=firebase)
            return jsonify(excluida=True), 200
        except Exception:
            app.logger.exception("Exclusão incompleta para UID Firebase; permitir nova tentativa")
            return jsonify(
                erro="não foi possível concluir a exclusão. Entre novamente e tente outra vez",
                codigo="exclusao_incompleta",
            ), 503
