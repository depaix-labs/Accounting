# Asset sale

The depreciation example that the Belastingdienst publishes under *Afschrijving*, with its four sales:
https://www.belastingdienst.nl/wps/wcm/connect/bldcontentnl/belastingdienst/zakelijk/winst/inkomstenbelasting/inkomstenbelasting_voor_ondernemers/afschrijving/

A machine of 30,000 is written off over 10 years to a residual value of 5,000.

| Unit | Used | Book value | Price | Gain or loss |
| --- | --- | --- | --- | --- |
| `gain_early` | 8 years | 10,000 | 11,500 | 1,500 |
| `loss_early` | 8 years | 10,000 | 7,500 | -2,500 |
| `gain_late` | 12 years | 5,000 | 7,000 | 2,000 |
| `loss_late` | 12 years | 5,000 | 3,500 | -1,500 |

The amounts are published; the dates and the VAT are ours. The depreciation isn't in the scenario: the test lets `DepreciationWriter` write it.
