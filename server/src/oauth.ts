import http from "http";
import crypto from "crypto";
import open from "open";

const AUTHORIZE_URL = "https://claude.com/cai/oauth/authorize";
const TOKEN_URL = "https://platform.claude.com/v1/oauth/token";
const CLIENT_ID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e";
const SCOPES = ["user:inference", "user:profile"];
const REDIRECT_URI = "http://localhost:54545/callback";

interface TokenData {
    access_token: string;
    refresh_token?: string;
    expires_in?: number;
    expires_at: number;
    [key: string]: unknown;
}

let cachedTokens: TokenData | null = null;

function b64url(buf: Buffer): string {
    return buf.toString("base64url");
}

async function postToken(payload: Record<string, string>): Promise<TokenData> {
    const res = await fetch(TOKEN_URL, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
    });
    if (!res.ok) {
        throw new Error(`Token request failed: ${res.status} ${await res.text()}`);
    }
    return res.json() as Promise<TokenData>;
}

async function refresh(data: TokenData): Promise<TokenData> {
    if (!data.refresh_token) {
        throw new Error("No refresh token available");
    }
    const newData = await postToken({
        grant_type: "refresh_token",
        refresh_token: data.refresh_token,
        client_id: CLIENT_ID,
        scope: SCOPES.join(" "),
    });
    newData.refresh_token ??= data.refresh_token;
    newData.expires_at = Date.now() / 1000 + (newData.expires_in ?? 0);
    cachedTokens = newData;
    return newData;
}

export async function oauthLogin(): Promise<TokenData> {
    const verifier = b64url(crypto.randomBytes(32));
    const challenge = b64url(crypto.createHash("sha256").update(verifier).digest());
    const state = crypto.randomBytes(16).toString("hex");

    const params = new URLSearchParams({
        client_id: CLIENT_ID,
        response_type: "code",
        redirect_uri: REDIRECT_URI,
        scope: SCOPES.join(" "),
                                       code_challenge: challenge,
                                       code_challenge_method: "S256",
                                       state,
    });

    const url = `${AUTHORIZE_URL}?${params}`;

    const { code } = await new Promise<{ code: string }>((resolve, reject) => {
        const srv = http.createServer((req, res) => {
            const qs = new URL(req.url!, `http://localhost`).searchParams;
            if (qs.get("state") !== state) {
                res.writeHead(400).end();
                return;
            }
            const error = qs.get("error");
            if (error) {
                res.writeHead(200, { "Content-Type": "text/html" });
                res.end("<h2>Authorization failed.</h2>");
                srv.close();
                reject(new Error(`OAuth authorize failed: ${error}`));
                return;
            }
            res.writeHead(200, { "Content-Type": "text/html" });
            res.end("<h2>Authorized. You can close this tab.</h2>");
            srv.close();
            resolve({ code: qs.get("code")! });
        });

        srv.listen(54545, "localhost", () => {
            console.log(`Opening browser for login...\n${url}`);
            open(url);
        });
    });

    const data = await postToken({
        grant_type: "authorization_code",
        code,
        redirect_uri: REDIRECT_URI,
        client_id: CLIENT_ID,
        code_verifier: verifier,
        state,
    });

    data.expires_at = Date.now() / 1000 + (data.expires_in ?? 0);
    cachedTokens = data;
    return data;
}

export async function getToken(): Promise<string> {
    if (!cachedTokens) {
        throw new Error("Not logged in — call oauthLogin() first");
    }
    if (cachedTokens.expires_at - Date.now() / 1000 < 60) {
        await refresh(cachedTokens);
    }
    return cachedTokens.access_token;
}

export async function getTokenInfo(): Promise<{
    access_token: string;
    refresh_token?: string;
    expires_at: number;
}> {
    if (!cachedTokens) {
        throw new Error("Not logged in — call oauthLogin() first");
    }
    if (cachedTokens.expires_at - Date.now() / 1000 < 60) {
        await refresh(cachedTokens);
    }
    return {
        access_token: cachedTokens.access_token,
        refresh_token: cachedTokens.refresh_token,
        expires_at: cachedTokens.expires_at,
    };
}
