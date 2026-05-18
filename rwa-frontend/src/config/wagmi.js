import { http, createConfig } from "wagmi";
import { injected } from "wagmi/connectors";
import { anvil, arbitrumSepolia } from "./contracts";

export const wagmiConfig = createConfig({
  chains: [anvil, arbitrumSepolia],
  connectors: [injected()],
  transports: {
    [anvil.id]: http(),
    [arbitrumSepolia.id]: http(),
  },
});
