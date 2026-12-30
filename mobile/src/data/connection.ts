import { getNetworkStateAsync } from 'expo-network';

/** Whether a call that failed did so for want of a connection, to say so. Not knowing counts as online. */
export const isOffline = async () => (await getNetworkStateAsync().catch(() => undefined))?.isConnected === false;
