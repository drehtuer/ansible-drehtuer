# Tasks

## 1. Ask the current registrar

- [ ] 1.1 Open one Hetzner support ticket asking whether staff can submit a DS record for `drehtuer.net` and `drehtuer.de` to the registries, quoting the two DS records from `publish-dnssec-ds-records`
- [ ] 1.2 Record the answer in this change

## 2. Decide

- [ ] 2.1 If Hetzner can submit the DS: record that as the route and skip section 3
- [ ] 2.2 Otherwise pick a registrar that accepts DS submissions (UI or API) for both `.net` and `.de`, and that keeps the existing NS records across a transfer

## 3. Transfer (only if 2.2)

- [ ] 3.1 Before starting, record the current delegation: `dig NS drehtuer.net @a.gtld-servers.net` and `dig NS drehtuer.de @a.nic.de`
- [ ] 3.2 Transfer both domains, keeping the NS records `ns1.first-ns.de.`, `robotns2.second-ns.de.`, `robotns3.second-ns.com.`
- [ ] 3.3 Verify after each transfer that the parent still delegates to the same three nameservers and that both domains still resolve from an outside resolver
- [ ] 3.4 Confirm no DS was added by the transfer (`dig DS <domain> +short` is empty), so the DS step stays a deliberate, separate act

## 4. Hand over

- [ ] 4.1 Note the route (who submits the DS, and how) in `publish-dnssec-ds-records/proposal.md`
