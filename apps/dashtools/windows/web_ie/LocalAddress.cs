using System;
using System.Collections.Generic;
using System.Net;
using System.Net.Sockets;

namespace DashToolsWeb
{
    /// <summary>
    /// Le moteur d'Internet Explorer n'est plus sûr sur Internet : seules les
    /// adresses du réseau local s'ouvrent sans confirmation.
    /// </summary>
    public static class LocalAddress
    {
        static readonly Dictionary<string, bool> Cache = new Dictionary<string, bool>(StringComparer.OrdinalIgnoreCase);

        public static bool IsWeb(Uri url)
        {
            return url.Scheme == Uri.UriSchemeHttp || url.Scheme == Uri.UriSchemeHttps;
        }

        public static bool IsLocal(string host)
        {
            bool local;
            if (Cache.TryGetValue(host, out local)) return local;
            local = Resolve(host);
            Cache[host] = local;
            return local;
        }

        static bool Resolve(string host)
        {
            IPAddress ip;
            if (IPAddress.TryParse(host.Trim('[', ']'), out ip)) return IsLocal(ip);
            try
            {
                var all = Dns.GetHostAddresses(host);
                return all.Length > 0 && Array.TrueForAll(all, IsLocal);
            }
            catch (SocketException) { return false; }
            catch (ArgumentException) { return false; }
        }

        static bool IsLocal(IPAddress ip)
        {
            if (IPAddress.IsLoopback(ip)) return true;
            if (ip.IsIPv4MappedToIPv6) ip = ip.MapToIPv4();
            var b = ip.GetAddressBytes();
            if (ip.AddressFamily == AddressFamily.InterNetworkV6)
                return ip.IsIPv6LinkLocal || (b[0] & 0xFE) == 0xFC;
            return b[0] == 10
                || (b[0] == 172 && b[1] >= 16 && b[1] <= 31)
                || (b[0] == 192 && b[1] == 168)
                || (b[0] == 169 && b[1] == 254)
                || (b[0] == 100 && b[1] >= 64 && b[1] <= 127); // VPN (Tailscale...)
        }
    }
}
