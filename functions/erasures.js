// Asks the services outside Firestore to erase deleted accounts. Each takes user ids and answers
// { done, errors }: the ids it accepted, and what went wrong with the rest. All three know a person by the
// Firebase uid, and none minds one it has never heard of.
// What each needs, and how long it then takes, is in docs/erasing-deleted-accounts.md.

const failure = async (service, response) => `${service} answered ${response.status}: ${(await response.text()).slice(0, 200)}`;

// One request for each id, since neither service takes a list.
async function eachOf(uids, service, ask) {
    const done = [];
    const errors = [];
    for (const uid of uids) {
        try {
            const response = await ask(uid);
            if (response.ok || (service === "RevenueCat" && response.status === 404)) done.push(uid); // 404: never had them.
            else errors.push(await failure(service, response));
        } catch (error) {
            errors.push(`${service}: ${error.message}`);
        }
    }
    return { done, errors };
}

export const eraseFromRevenueCat = (uids, { projectId, apiKey, fetchImpl = fetch }) => eachOf(uids, "RevenueCat", (uid) => fetchImpl(
    `https://api.revenuecat.com/v2/projects/${encodeURIComponent(projectId)}/customers/${encodeURIComponent(uid)}`,
    { method: "DELETE", headers: { Authorization: `Bearer ${apiKey}` } },
));

// The project keeps its data in the EU, which has its own host. One request takes up to 2,000 ids.
export async function eraseFromMixpanel(uids, { projectToken, oauthToken, fetchImpl = fetch }) {
    try {
        const response = await fetchImpl(`https://eu.mixpanel.com/api/app/data-deletions/v3.0?token=${encodeURIComponent(projectToken)}`, {
            method: "POST",
            headers: { Authorization: `Bearer ${oauthToken}`, "Content-Type": "application/json" },
            body: JSON.stringify({ distinct_ids: uids, compliance_type: "GDPR" }),
        });
        return response.ok ? { done: uids, errors: [] } : { done: [], errors: [await failure("Mixpanel", response)] };
    } catch (error) {
        return { done: [], errors: [`Mixpanel: ${error.message}`] };
    }
}

// The functions' own service account, with the one scope that Google Analytics asks for.
const METADATA_TOKEN_URL = "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token"
    + "?scopes=https://www.googleapis.com/auth/analytics.edit";

export async function eraseFromGoogleAnalytics(uids, { propertyId, fetchImpl = fetch }) {
    let token;
    try {
        const response = await fetchImpl(METADATA_TOKEN_URL, { headers: { "Metadata-Flavor": "Google" } });
        if (!response.ok) return { done: [], errors: [await failure("The metadata server", response)] };
        token = (await response.json()).access_token;
    } catch (error) {
        return { done: [], errors: [`The metadata server: ${error.message}`] };
    }
    return eachOf(uids, "Google Analytics", (uid) => fetchImpl(
        `https://analyticsadmin.googleapis.com/v1alpha/properties/${encodeURIComponent(propertyId)}:submitUserDeletion`,
        { method: "POST", headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" }, body: JSON.stringify({ userId: uid }) },
    ));
}
