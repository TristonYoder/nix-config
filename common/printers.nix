# Shared printer definitions, addressed by IP over IPP.
#
# These printers advertise via mDNS/Bonjour, which does not cross VLANs, so
# discovery-based queues disappear on any network other than the printers' own.
# A fixed ipp:// URI works from any VLAN that can route to the printer.
#
# Both queues use the IPP Everywhere driver (driverless).
# Keep the printers on DHCP reservations, since the URIs pin their addresses.
{
  Front_Office = {
    description = "Front Office - Xerox VersaLink C415";
    location = "Front Office";
    uri = "ipp://192.168.50.79/ipp/print";
  };
  Back_Office = {
    description = "Back Office - Xerox VersaLink C415";
    location = "Back Office";
    uri = "ipp://192.168.50.91/ipp/print";
  };
}
