Lead l = new Lead(
  FirstName = 'Sam',
  LastName = 'Pilot',
  Company = 'Acme Manufacturing',
  Title = 'Director of Sales Ops',
  Email = 'sam.pilot@acme-mfg.example',
  Industry = 'Manufacturing',
  NumberOfEmployees = 400
);
insert l;
KahafLeadQualifierService.Result res = KahafLeadQualifierService.scoreLead(l.Id);
System.debug(res);
