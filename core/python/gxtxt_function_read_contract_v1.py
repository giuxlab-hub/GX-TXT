"""Select immutable historical Function data contracts, never old executable code.

The original Host and managed worker independently call this fixed selector
under their genuine current source/runtime owners. Only exact package-owned
contracts explicitly registered in the current trusted catalog are eligible.
This same-scientific-sources profile grants read validation only; construction,
publication and numerical execution keep their existing current contracts.
"""
# SPDX-License-Identifier: GPL-3.0-or-later
from copy import deepcopy
import hashlib
import json
import re

# This original AST declaration predates two changes confined to Viewer presentation.
# The stored notation, Units and scientific validation sources still require exact identity.
JOB05_AST_DECLARATION = (
    'function.scalar_real_ast_v1',
    'c1f278d520a5333453987c651ef0b17026b846c0979de712268a619d958db874',
    '2c7039777e58a014aae7f0efe4080db32804d5f0725e53b7327efafb75d4b7a3',
    '727342941f293c261e1a69cadb8b5d60b706d4bae6d9f5aeaab3d30862e52223',
    '3cff87ffa6650560553936e25bd342b75f86b666b0a39c5f3a112e6235fd8232',
)
JOB05_RETAINED_DECLARATION = (
    'polynomial.scaled_binary64_v1',
    '88b2f9147ebd66366766694f494681c8492246d93ab44fc7849eafd465b33252',
    '5e61f058db73b9887d1eafe55d6f5fde46559356194d6399b439c09dd8a1e661',
    '37776d0a9578afd4611b99d9f69a35f57bc087134e0fe768fb0cc5b9639afdfa',
    '4ab1cc419c67fbc03c305566c26fc62cec6b5a95c9fddc8dc08d5c090e11e3b8',
)
JOB05_AST_VIEWER_CHANGES = {
    'core/mathematics/formula_layout_v1.py': (
        (33281, 'ae824ad48fe4eb04f967af6de01986af42f618412371d88a5a9405a000d00045'),
        (44959, '9d1c31773a897931ad23d8296381d0d79a794a13b1860de5073a429ec04b5c69')),
    'core/mathematics/function_inspection_v1.py': (
        (10193, '13fd6d49d539ece6e16da2c7c97a583f60a7a0879c688c5c92797a335bc621e6'),
        (10433, '835fb484693efc0d475ccc9a7ba4cdb591fece50d82464837836ff18ccc0aeb3')),
}

SERIES_PROVIDER = 'function.functional_series_v1'
PIECEWISE_PROVIDER = 'function.piecewise_real_v1'
PHYSICAL_PROVIDER = 'function.physical_surface_v1'
KOREN_PROVIDER = 'function.koren_static_6bx7_v1'
FOURIER_PROVIDER = 'function.fourier_partial_sum_v1'
PULSE_PROVIDER = 'function.laplace_rectangular_pulse_v1'
VARIATIONAL_PROVIDER = 'function.variational_quadratic_v1'
PROVIDERS = {'function.accepted_exponential_v1', 'function.accepted_callback_descriptor_v1', 'function.accepted_pchip_v1', 'function.quantity_nested_polynomial_v1', 'function.quantity_pointwise_sum_v1', 'function.quantity_real_ast_v1', 'function.accepted_polynomial_v1', 'function.scalar_real_ast_v1', 'function.finite_sum_v1',
             'polynomial.scaled_binary64_v1', SERIES_PROVIDER, PIECEWISE_PROVIDER, PHYSICAL_PROVIDER, KOREN_PROVIDER, FOURIER_PROVIDER, PULSE_PROVIDER, VARIATIONAL_PROVIDER}
SERIES_BACKEND = 'plugins/models/'+SERIES_PROVIDER+'/numeric-prefix-backend.json'
# Archived data declarations and their original registered Numeric inventories.
C114_SERIES_MANIFEST = '1409c7ad6b8eb1b710157a736e10e0891ac1deaf88ac3e787e628cb89f8e339e'
C114_SERIES_ACTOR = 'a0c096f238cece45653fa2c16c8e3bdf9e2af2278585e3ca8d86f439bd1ecf51'
SERIES_ACTORS = {
    C114_SERIES_MANIFEST: C114_SERIES_ACTOR,
    'bde0182d79ed5b0edc77384df6c7150efe6d6934ba5bdc1756f18fe10902bdf8': '9d7306b918dd19cda8a903d0911ab18cc31133ea55355af2a11ad840593c93e2',
    '8683a84af35a2e68a35952f1971c43097cad6ec96309db539cc3965d7ea72b5a': '7a89579c71b67f3f361869daeadda569c83c3bc880dd51d75911cca38f07982f',
    'c42c73b9fae978e9a3f8228a058a58bc364586e93c0de8c044c2606cde1f9505': 'd84ed01dad401284b860ed0c1b06cbb0de81da7ed8a4b35cfa6ae494dede9792',
    '6e1a126f72febab3dc5e6fd5de9a5d1d5b3c6c34042b1b87eb8b4bbef97c1388': 'be9c3303d11ad200e1fded06737a0f5df328b3d583445b4986230c34d9e43e10',
}
READ_CONTRACT_POLICY_SCHEMA = 'gxtxt.function-read-contract-policy.v1'
REFERENCE_FIELDS = {'provider_id', 'manifest_sha256', 'profile_sha256',
                    'backend_sha256', 'catalog_sha256', 'compatibility'}
SCIENTIFIC_FILES = {
    'schema_dispatch_v1.py', 'provider_manifest_v1.py', 'scalar_semantics_v1.py',
    'definition_graph_v1.py', 'ordered_scalar_v1.py', 'unit_type_semantics_v1.py',
    'lexical_semantics_v1.py', 'finite_index_law_v1.py', 'binding_policy_semantics_v1.py',
    'domain_semantics_v1.py', 'notation_compiler_v1.py', 'ast_function_semantics_v1.py',
    'ast_function_notation_v1.py', 'ast_function_v1.py', 'original_numeric_value_v1.py',
    'retained_state_transport_v1.py', 'installed_retained_profile_v1.py',
    'scaled_polynomial_semantics_v1.py', 'retained_polynomial_function_v1.py',
    'retained_polynomial_notation_v1.py', 'source_projection_v1.tcl',
}

FINITE_PROVIDER = 'function.finite_sum_v1'
FINITE_RULE_V1 = 'gxtxt.rule.finite-polynomial-sum.v1'
FINITE_RULE_V2 = 'gxtxt.rule.finite-polynomial-sum.v2'
FINITE_DOMAIN_SOURCE = 'core/mathematics/finite_sum_domain_v1.py'
FINITE_RULE_SOURCE_V1 = 'core/mathematics/finite_sum_source_v1.py'
FINITE_RULE_SOURCE_V2 = 'core/mathematics/finite_sum_source_v2.py'
FINITE_NUMERIC_SOURCE = 'plugins/modules/math.numeric/api/numeric_api_v1.tcl'
FINITE_NUMERIC_BACKEND = 'plugins/models/function.finite_sum_v1/numeric-evaluation-backend.json'
FINITE_EVALUATION_WIRE = 'urn:gxtxt:mathematics:finite-polynomial-evaluation-wire:v1'
FINITE_QUERIES = 'urn:gxtxt:mathematics:finite-polynomial-queries:v1'
FINITE_SCHEMA_ADDITIONS = {
    FINITE_EVALUATION_WIRE: 'core/mathematics/runtime/finite_polynomial_evaluation_wire_v1.schema.json',
    FINITE_QUERIES: 'core/mathematics/runtime/finite_polynomial_queries_v1.schema.json',
}

DENSE_SCHEMA = 'urn:gxtxt:mathematics:operator:parameter-indexed:v1'
DENSE_SCHEMA_PATH = 'core/mathematics/runtime/parameter_indexed_v1.schema.json'
DENSE_OPERATOR = 'gxtxt.math.parameter.indexed.v1'
DENSE_SCHEMA_SHA256 = 'e762ef666a84b7ce892b7f4c340061c8a817b40ef6e4f65e984fb6deda57bc4a'
PREFIX_SCHEMA = 'urn:gxtxt:mathematics:geometric-prefix-evaluation-wire:v1'
PREFIX_SCHEMA_PATH = 'core/mathematics/runtime/geometric_prefix_evaluation_wire_v1.schema.json'
PREFIX_SCHEMA_SHA256 = '31773a8e2ffc2254d903864937de51e40c898e91567692f8edc8c034b5d7dc52'
PIECEWISE_SCHEMA = 'urn:gxtxt:mathematics:piecewise-evaluation-wire:v1'
PIECEWISE_SCHEMA_PATH = 'core/mathematics/runtime/piecewise_evaluation_wire_v1.schema.json'
PIECEWISE_SCHEMA_SHA256 = 'e345bff5b3009d2acf3ca785ae3dad0e232cff7d896f5c7e0d52f6201f60f887'
FINITE_DENSE_BACKEND = 'plugins/models/function.finite_sum_v1/numeric-indexed-backend.json'
C108_FINITE_MANIFEST = 'f84bffa51dec2280f564f4a90b5ec8f7934700445034a5173089a041b85c9699'
C108_FINITE_ACTOR = '596870c47683e0c2d2098a2778bdd5ae3af5ce31d8b4e09012809ab76f223896'
C108_FINITE_ACTOR_ARCHIVE = (
    f'plugins/models/{FINITE_PROVIDER}/read_contracts/{C108_FINITE_MANIFEST}/numeric-indexed-backend.json'
)
C114_FINITE_MANIFEST = '8039e001c9a6f08f180d3258f4f784d8786edce16cf8b079506f3b2a1fb0b76e'
C114_FINITE_ACTOR = '3ab5884e88742dbabfb4335bd5457598de8eb057d29491aecbf2a0be5c842c60'
C114_FINITE_ACTOR_ARCHIVE = (
    f'plugins/models/{FINITE_PROVIDER}/read_contracts/{C114_FINITE_MANIFEST}/numeric-indexed-backend.json'
)
DENSE_ACTORS = {
    C108_FINITE_MANIFEST: (C108_FINITE_ACTOR, C108_FINITE_ACTOR_ARCHIVE),
    C114_FINITE_MANIFEST: (C114_FINITE_ACTOR, C114_FINITE_ACTOR_ARCHIVE),
}
C105_FINITE_MANIFEST = '29a6550dae6cdfd74fbbaf007c691a511b7635544e1fc99af25b9c59a6ffebdf'
C105_FINITE_ACTOR = '855c539c0a10c8b7a8eb8b0f83e6acbefc45528e7debec888797f95b7895b168'
C105_FINITE_ACTOR_ARCHIVE = (
    f'plugins/models/{FINITE_PROVIDER}/read_contracts/{C105_FINITE_MANIFEST}/numeric-evaluation-backend.json'
)

# The exact last Function registrations before the Plot policy was refreshed.
C116_CATALOG = '89c815f577ed92ee6084fb2748efafeb32073076faac4c00b66937456935162c'
C116_MANIFESTS = {
    'function.scalar_real_ast_v1': 'd10a34a7e8376eaef3ef2daf67273e0649ef049e6a8b4b44d9ee53512c4787ca',
    'polynomial.scaled_binary64_v1': 'b6f3d304a1310e3e2687154e1e72e06463f839a5613fd760c153a643125f054e',
    FINITE_PROVIDER: '5c97dee20fe0a53d6efb0e567290d2b2434e603d0ff16e99664043343fdbac55',
    SERIES_PROVIDER: '7855e08cba3a4558148b945ea0ea4d3b107b8f3da1d30b9c2f8f2a41302c295b',
    PIECEWISE_PROVIDER: '2e60b51aabfd54ad31ad038c3f05fc2d701330d04e0d3fbb634468ae5a232358',
}
C123_CATALOG = 'bc6bb3be3faa885e53d3820612fbc56a908d293ac9b4a63ba5d4ef6318dadc84'
C123_MANIFESTS = {
    'function.scalar_real_ast_v1': '21189171d878b7728dc345c18188aac3c1a95a9f84c39c28f3413e067e8be563',
    'polynomial.scaled_binary64_v1': '793c89fbf8235123907840416f3b5bb55b6b5d72bab5a8b0deb4df20eee5bbd6',
    FINITE_PROVIDER: 'fe01450d5b4ed76c16af18d18613e91bc59318aeed46330bba172200b00200cc',
    SERIES_PROVIDER: '7f5b7bab1d930727a6c475167b43296b06d39221fce1b32bf2e465bc8804fe1d',
    PIECEWISE_PROVIDER: '881e1b8338ad014e735c6607bc6f578a31b9e17a72c19496dbc01b7e94e8b948',
}
C125_CATALOG = 'b078fd09c04ee2a2f8b0c4621b37d974ecd983d97c3bf83f65a4ed05030d61d7'
C125_MANIFESTS = {
    'function.scalar_real_ast_v1': 'e907e5f576063d18f7633fcff26bb5027cbdf99dcd8d9a484ef9652cea59f73e',
    'polynomial.scaled_binary64_v1': '21ec8df680dd1e369ae8f8a109d9a423aef57a04db4f79248040c9f35eb44a6f',
    FINITE_PROVIDER: 'd15a4803cda7f8eb2ed804e76c2c27abe1371eb70bad9a01a5b84624a34fe929',
    SERIES_PROVIDER: '1a07c8a01e4bf33c6c9d90903ac1e040a95c6cbf22775f87ff0f94068fb799a6',
    PIECEWISE_PROVIDER: '49eabf4f76dfdf88c97ea334cce8393f60a7106f4065f41f2c8d196ef7408d1b',
}
C126_CATALOG = 'c934a3f8f400c16ebb5ed9c20b10472fab01c9c23671096a93a3b76eab20cb59'
C126_MANIFESTS = {
    'function.scalar_real_ast_v1': '380a763c3b4f9eed3a3256662d3328f5d71e5c74144bbc9ec6b1b856a1faf976',
    'polynomial.scaled_binary64_v1': '1292378e4509b30fc1ac8b223c6ae48fe632b2126e01db55706d64521bbf40f1',
    FINITE_PROVIDER: 'e6b8936975ed7297cbaa0fe907cb8043f3ba02b073634cbcbd3b4bb1aa34e2a5',
    SERIES_PROVIDER: 'd946835137262dad7289ffdef145b6baf3399b33b93ef7febbe616312108022e',
    PIECEWISE_PROVIDER: 'b3123792dc3029c4823142c4122eee88c0000946639e7e841f036c6cd4e5bab6',
}
C128_CATALOG = 'e69a7019b3e4f152df4364fae0f183e5cb65030e3d9ec4e3d87e0543e3ac1546'
C128_MANIFESTS = {
    'function.scalar_real_ast_v1': '03bfa8108c6ee1ecc22552c70d69d35b7a023dd6ab0e5410225b308efff09c5d',
    'polynomial.scaled_binary64_v1': '55198c979e5b23c29ae295ecdbcc9d36ed04d5c19e94988bf00fdbbc609d4d50',
    FINITE_PROVIDER: '32b79db6ea59b157aee7931a1e0869426bfa7b6fd62b6134cd44486aa4d825ac',
    SERIES_PROVIDER: '23a9040a0840aedef8aa9571075fabc5ee4c9d0f5620495b8abe876e2c250a6f',
    PIECEWISE_PROVIDER: 'f17e3d6c066b886321af63e83984324ded0e5b2d4f7f56979cd95d477e86c153',
}
C131_CATALOG = 'd18fb1f43d8e54ea910cfe8fa077e5f41f75fda563aa46a4875ce8668473ca13'
C131_MANIFESTS = {
    'function.scalar_real_ast_v1': '7467477ab34ee699556575b71c74a97de58c6c20bf43392b751bd0861dbede5c',
    'polynomial.scaled_binary64_v1': '581043618b90ed1f1c666127807175674802e35340a97054c783d9ee12707ed7',
    FINITE_PROVIDER: 'adb1b0e585109d9eefde9d9c90b06c63dfc403cf90daaaad732ae7833eabe315',
    SERIES_PROVIDER: 'f9a1ade860ed5f8211083f5d48ee00ada7dd95840a3b6ab58ccf26b27ee241a1',
    PIECEWISE_PROVIDER: '48258fc101594e7a62ecd2bf0606bb0ace4415c62c3275341c42b9617320bcb5',
}
C133_CATALOG = '603057ece2e668f42bf76ab11440f4c6987063c8117b26aba5b7d43e77a281d8'
C133_MANIFESTS = {
    'function.scalar_real_ast_v1': 'd21b7e491859bbff49d723a32e30387ca89e4bde6c6603211afdb005bea84d3f',
    'polynomial.scaled_binary64_v1': '2032bf360f455fd259f1989445bfe7d9b9db8f98cf776ad0a43c3d5ec0fcda73',
    FINITE_PROVIDER: '6234e46ec5c68259202b9bdfdfad0131368625fcafa422e81f008eb23959f067',
    SERIES_PROVIDER: '67f8d5db000346bc54393101c811aecfe4a50cfa2116c25ff231f15935b907d4',
    PIECEWISE_PROVIDER: 'ddbfc1ff3c2d99a4537a8284567e651ca8abf925a0c70b160b895c6f6b03dfc1',
}
C129_CATALOG = 'e03c7a2acf44c56be264e38858f76c5681caf17b1427bb1367633f6e0bccd82f'
C129_MANIFESTS = {
    'function.scalar_real_ast_v1': '271f700364b5b69e785ebc9e2d17e78a8b2012ab4d49bbeeffc553e22362c16d',
    'polynomial.scaled_binary64_v1': 'e4999cb151de01cfd90bf46a0c0f8d649a6237fe9c8f3845c071a11e513e8d7e',
    FINITE_PROVIDER: '1400f60cd7823a02734261ec3c6e1921edb831c684f18658948d6bfcf8d2cd0d',
    SERIES_PROVIDER: 'de432f43e207ea34c70b18a14ad98ea53bb2b9aec644762ef460c914015976dc',
    PIECEWISE_PROVIDER: 'ed88791d5faf07e4408f9d227e9deea818818377cc69844ddfacf3ee5a09af55',
    PHYSICAL_PROVIDER: '7e8058dd530e81df6bc6e3f5b62e56686f715d270e79cc3ba56422dd7deb54f2',
}
C136_CATALOG = 'c6f292eb84c400075635a58ba150e5f319bb0b82e12a4ab23962bcd73980b1a3'
C136_MANIFESTS = {
    'function.scalar_real_ast_v1': 'ec885254d2f37ac5522be26c86e8f13db871fc52b5b8fe756b024f31c65890b2',
    'polynomial.scaled_binary64_v1': 'd79d1b8b45a981e7903298aa6f29d3fd2be43e3732e9fff3ca7053bce3037128',
    FINITE_PROVIDER: '6c1bfbab59979195e5ab0d57cb17675bee32b86cc4bcefbb1b8f2f95bbd20b68',
    SERIES_PROVIDER: '7a197f8f8ef0d50cdc690dfe631e8ab47c163409aab519fcb1959a66dbdf79a0',
    PIECEWISE_PROVIDER: 'e9ba93950c47b9c7d518e7a70c6925614d00482e8796976f0960918ffac8bf48',
}
C140_CATALOG = 'aa066b7b5da59ee903b3684ec4a246d3d9d9d5fc9735a61d49f8d1c98179c4e1'
C140_MANIFESTS = {
    'function.scalar_real_ast_v1': 'd15d54a2742e0b69b614fb7eae84539ec6d66eb8119f7aafe30b7315d1bd8051',
    'polynomial.scaled_binary64_v1': 'fe876cf677d81df441474471ca2446f7fb8f5c11ca866f4ae9afbdbb402d215d',
    FINITE_PROVIDER: 'd5ae9b242c50009b01c12e1ff065b8d09400f4356fd4c4e776bc91366920e9df',
    SERIES_PROVIDER: '30d5567bf68c77be1fabf9e12aabeea8dc934fe031dafb28e32ccc276d84ac42',
    PIECEWISE_PROVIDER: '06070b14af4c76eea656ff60a13b2712add28b06b91d017ac24284788d92a6d8',
    PHYSICAL_PROVIDER: '3a150615c8e882ee47a5ea4f5acb8a984ba2d8d19cc149df0e1dbfb4d2b59bdb',
}
C141_CATALOG = 'a33104645e5c63bdc4db15adc4d441015eb73137b5a5787d15dabb807df496b8'
C141_MANIFESTS = {
    'function.scalar_real_ast_v1': 'd0e9e6aa601e6001c038eda156ccd4b3e6406f7a74a40f5faa2db278891896b7',
    'function.finite_sum_v1': 'e10bacb420f01bf6a4e2b7edd13ff1ed8ea0aab43c4353395d64c3a44e947165',
    'function.functional_series_v1': '5e4d715526022aab90e6ce3027aafa59b72583fff8f7b6c8d2462fb2e37f30b9',
    'function.piecewise_real_v1': '5057a25aa4490606a8ed953acd7b5ca4c37688536edaa0c8a100be26f60de534',
    'polynomial.scaled_binary64_v1': 'af24ec4bb7693e5e11e4d70d0f88c73ad66a953ce2160a40f6841a7013466a26',
    'function.physical_surface_v1': '2bdccecee889ff37bc67d5b42965afc6ff2659ead5a3639a7f2ed22b6b9d3126',
}
C142_CATALOG = 'e449755d20e890aec702162c2be695bc32f62c499c432eda62977ff6cfe03b08'
C142_MANIFESTS = {
    'function.scalar_real_ast_v1': 'c76eb3e1ba69253e2e0a5d3c9a941fee471922b2caa1c7690df126f4939bf1a7',
    'function.finite_sum_v1': 'db2d19d349cd9bee5376028102c8b340dccc5752afcdd3ee8fbfefdcaa9e4fe3',
    'function.functional_series_v1': 'f1ffc43fe322a53837b177b49ea900a4d00f344c5d2395490cfcfc7efd66b4cd',
    'function.piecewise_real_v1': 'c2a139faf3f3e6507ad89e2125a5f9f2030a9c4d5fa8dd9af3886b41b780e0b1',
    'polynomial.scaled_binary64_v1': '52f57dfc4b88634b8fc6a1daa373c834843e7250cbaee3f52bca294a79639565',
    'function.physical_surface_v1': '443989c1146873c10387aca42c0b6065b90e5bdbfd4c0079af08e7d284640948',
}
C143_CATALOG = '7857d42320bcf93da65727ffd82b6de652b29babb153cbaf495622a376265030'
C143_MANIFESTS = {
    'function.scalar_real_ast_v1': 'bcdbcccdb981b166530485338732db8f34a5eb132531e0b49d291dfcb4edc28e',
    'function.finite_sum_v1': '703a76b6c7e0b0277bb285d6b81cc91199a3179b4e02c9e4e64a2be74214307a',
    'function.functional_series_v1': '9c935b1f2bf2b47f1733eaa43f945dbb9cc93fc403154c4714ca77b02aa1082d',
    'function.piecewise_real_v1': '6cbf02cfea41d9f93d9728df216e390f164872fe49db05c4d024cd8511689629',
    'polynomial.scaled_binary64_v1': 'c8e3bafc98d08d518e4ba2a5a3be1c7772b16a227d84150903f741cbb462d7b6',
    'function.physical_surface_v1': '3bfb21ce8d1f3fb756c67155166512f920d9cc7cfa9bc5dde249679de884eaf5',
}
C144_CATALOG = 'f8540b0a2b105a218b357921134fff22873b2dfa6faf27ebe500828a673e1af2'
C144_MANIFESTS = {
    'function.scalar_real_ast_v1': 'f7209fc2c74534310872a1bf9b595415313665d0c2d3a6ece3feb45a24e546cb',
    'function.finite_sum_v1': '3b2aac59bd66499282cfaf374d83ae6282119b5423743751344621263458be9b',
    'function.functional_series_v1': '822365f3bcccd1e5706dfb7ef91724b7784ee8e0934b35b2e9bde4e3ee4301f6',
    'function.piecewise_real_v1': '496db3acc5b5f523cbc22470cb1089e984ee5150f9c04ecb67afe11dc5833716',
    'polynomial.scaled_binary64_v1': 'eb35e280c867ebc69738c454d12bb85d4a14050a90d3fd40e6e52945987b3f12',
    'function.physical_surface_v1': 'f63d71f6883b602ffb855903641c55ff326e10afecaf5994c5158210cc465434',
}
C145_CATALOG = '5f2ef0308a2e119b9739c3721c4b55639190ddde0cdfaca94fde8772d51fe765'
C145_MANIFESTS = {
    'function.scalar_real_ast_v1': 'a448372aafa0bc84b73f877d42c94a4c81cd111269b3a07893d906a390f289ae',
    'function.finite_sum_v1': '3e726fef259bc9f096a1ccea5877dccf7bf31478f9c431f8199f0ec3c23745d1',
    'function.functional_series_v1': 'c3b11b76cffd346a91077450d4f63f01fcd2be37c8008e4886bcde27a614223e',
    'function.piecewise_real_v1': '93b9501f82749170ed13c3dab5c4a41c24dc14059880519822fb87359f8aaddf',
    'polynomial.scaled_binary64_v1': '56759b19f899a421eb644dddd47a008b183e95256a67ba46912dc5ebef9d9b9e',
    'function.physical_surface_v1': '983e09c83514135126e635264d6337baf92da4df2f88f029194b85d97356f662',
}
C146_CATALOG = 'f0e6083c95fafc94c69916390e90787625b11e5b7e6fc06613c9f25d9e758795'
C146_MANIFESTS = {
    'function.scalar_real_ast_v1': 'b087ecf13b51d893b415780470375db5fb657fadec571446339b6cef721f4a92',
    'function.finite_sum_v1': 'f1b813d5648b0ad0ef81fe589de94ba24894dc1962b5e868c4a620123cec9449',
    'function.functional_series_v1': 'b2f255484cd00d33875ca11058895e8add0830db1c40f091b66805d29cf11d30',
    'function.piecewise_real_v1': 'ddfa3af59ba7c74b647a3741ebd19fa02822a1f437a7bb291a81011998acc4ca',
    'polynomial.scaled_binary64_v1': '8534e3e5e00d505aee9b0f1ddf92b2915ef78f53e9011c92b8d6b0ce80091e60',
    'function.physical_surface_v1': '84771d4030ed65d3565c207799954d9e4f35f2c34ee71d635f5a2042d559d77b',
}
C147_CATALOG = '4d42dfef6189015b5c9ea83ec0edba77af6573b0c3efde41cc8af6952a4cff65'
C147_MANIFESTS = {
    'function.finite_sum_v1': '23c2c1086419c2358445634b898f4e25d3a5a621a7a5350f4bd8bff0f128d15b',
    'function.functional_series_v1': '6bc45f8d87f14371ce29db5f5b3c4e335329712b4a8ba7a3abffd3121b774217',
    'function.physical_surface_v1': '8b21bc88b89fb17c67dab39e8da7a7d1a8d79a6c0b83fbe8f3ef69d8ba78f26a',
    'function.piecewise_real_v1': '7fd420a75bef2e59d721398d9314be4121a0d7c51be74e4605fea9f33ad69b62',
    'function.scalar_real_ast_v1': '09e5d394e47c644258434b9b8b58b8370820f0183c9c955cba2eb2aa9b5f1ad8',
    'polynomial.scaled_binary64_v1': '5fd6765a453eebacb0c7a7a163f7faa327382450be454e6a13416df53808a097',
}
C148_CATALOG = '3d8d3b81a255ae4b2f93421c2a96d19b476c9f49e4dda3655093f97480369e82'
C148_MANIFESTS = {
    'function.finite_sum_v1': 'eb8face6b373617ce3dadfebb148690870b12c01e5cb568bacffea85ba709d9b',
    'function.functional_series_v1': 'd826230a6016146e5324631f9fa26eecd1f12b9d931d440d1ad01c699e5e25c3',
    'function.physical_surface_v1': '3f36f6c9234111ef1c20b82afad7217ca94f807a96dbe6437d8a39218fd64f15',
    'function.piecewise_real_v1': '25699ebb9d81551d4d8a233d2b852518f6714a400c8548aa7ac5cca7e36d8f82',
    'function.scalar_real_ast_v1': '8d5c9e318b1f4b68761f318da747d32261922ff1dcbb05f249a7cf68590a10c1',
    'polynomial.scaled_binary64_v1': '3e8b52df0b6060a0c68f2070422ec0d5a9ee610a607338baa1c7b88e6fc58751',
}
C159_CATALOG = '9c5e13ba96a85b384dab545e8d5c0d3ee4e80f5fb279dc3d30eb5512667b4269'
C159_MANIFESTS = {
    'function.finite_sum_v1': 'f617c2e8e713f0ddc63588128faad5ac81bccc61a29f053dc8c4f4e11b86eeff',
    'function.functional_series_v1': 'ece4a174f3639b7a43299bd9c028b1b5fc27fff989015dcb4cf0f559acb20bdb',
    'function.physical_surface_v1': 'fe1bdd6f10076154062a216918179698864cdba1d3601ce3e002db2c640da339',
    'function.piecewise_real_v1': '76c4224aefe2b6b8f5be49b32a139453646a8903aa6fc85decb2cf292c7a25f6',
    'function.scalar_real_ast_v1': '0d21e31b50d7c775a594f12120698993810dcd4b41d040b39332c88793f41dba',
    'polynomial.scaled_binary64_v1': 'feb9b3071ab7a0b6bb6ea78dc3f61f5bbcee40dc4160c39429f0f04990a2dba3',
}
MARKDOWN_RETAINED_CATALOG = 'd7d5558eed6944ffc41578cdcee544c5cb9f8fd46613d18f006d9f6bde3154e4'
MARKDOWN_RETAINED_MANIFESTS = {
    'function.scalar_real_ast_v1': '9ed5940e61096557ce1123e0cd590cae8fbe6c5098d8e7b88512319f6a05061a',
    'function.finite_sum_v1': '6bc63a8db8f0e393caae35563801bd04b0623e34a7dcd383d55f8e6108c12ac4',
    'function.functional_series_v1': '09b5bde5fb3612361c21521d97645870cd2f1d1cab9c2fe168a0970290e0d0f1',
    'function.piecewise_real_v1': '914f4f34d096b39f53cbe1dd0faea1fb651f76b7f9674a7d79acc5a5995f8328',
    'polynomial.scaled_binary64_v1': '43829f548a47a77c3fb691ff6a0ba8da767cd1c76d16b68afde9f9b845f70225',
    'function.physical_surface_v1': '9dd0e3e3decf6e0c461581bc6902f6dc616f5c55af924cbefa2abb67a010303a',
}
E01_CATALOG = 'e166931d1f374dac9c7fcbe6b0c1fb4f3f9e54b0cbe3ea71736ad1fa9c408e1c'
E01_MANIFESTS = {
    'function.scalar_real_ast_v1': 'bb61230d556165d48ac02da539f1ff3d909f911a54f8cdc68ee8927b4f148bb9',
    'function.finite_sum_v1': 'f71cc91894764921933899bc3ea30ad027f4f4320bd278392abe2efecd9bdbf1',
    'function.functional_series_v1': '64be4710172c623c5f3f5fb459b41b540c9eb437fda103f82f3a7fee54931dd9',
    'function.piecewise_real_v1': '8dd8e37c814a4bf0a7eae5f2091e74ef585b242ad50e09c86c90e242cf571792',
    'polynomial.scaled_binary64_v1': '34cd24fede43d97745f4c514d7466848254ce6c4610290793b73571027386bca',
    'function.physical_surface_v1': 'c7fd43334bc0577694ae7fc7fd4f165325f87c13e482e1e85b27c98a697ed582',
    'function.koren_static_6bx7_v1': '5c3181b344942d81e14e78d3f9393bdf2200609400fe412c44662e13d54a2aa8',
}
X_LEVEL_PARENT_CATALOG = '2257bbc56f29cb7af081775c3538036cd94abc4f988b33ed2277eb8c63f0b071'
X_LEVEL_PARENT_MANIFESTS = {
    'function.finite_sum_v1': '89ed548790e0d39cbfa3f599114bc9524d806d8b8acf26372b1c5da0d254209e',
    'function.functional_series_v1': '5b792d310b5547313033e3f27af5ce97daeff525ceae2b168e09c17ff933ed00',
    'function.physical_surface_v1': '6df94da97ba159c38e9a685b0f0201b054b6117f143f03204508c318ddb612d8',
    'function.piecewise_real_v1': '1983170deb39da099375c60d8911d274b0a3fa236a1b68f9723b9e3a163f9c04',
    'function.scalar_real_ast_v1': 'ef9fbc06c045ee7801aebcf720c082966fcb028cde3c64f5b2203d9049f9125c',
    'polynomial.scaled_binary64_v1': '89d012f9bca652603638f86dc2b487a551568c97c8686c6f15d09ed93194f7e6',
}
APPLICATION_PACKET_CATALOG = '74cafd2e079d7edd6b2be916b0e6373c651b060da5e732c4c8a92926a55225f3'
APPLICATION_PACKET_MANIFESTS = {
    'function.finite_sum_v1': '1ba4fe1894e26f00b7d31678561f3becb438653bd5cec893e4b4cc5ca0e971b8',
    'function.functional_series_v1': '5e82d75771184e420fe4a918b2edb77e00ff6d3cc92f41fc0fb81fe53c21b12b',
    'function.physical_surface_v1': 'ef41f163408cb70dff5459a3a9812367bdc7758ce0b5ca55317d07f6141fcf1f',
    'function.piecewise_real_v1': '4bee4cfc4375459399b1f20e129b5d1ac1c9b600f84f005c7d04512b7ddcf014',
    'function.scalar_real_ast_v1': '718e430a769cda0b49095fcd8d07829beb3ac2469c50bd6235fbc4ac03c1541b',
    'polynomial.scaled_binary64_v1': '0fe26be479fc71810c3da86fa61ba06907da5f7e35fcad31c2b22241dd03f6e1',
    'function.koren_static_6bx7_v1': 'ee38f26300f36dfc4cdcc36687fd50665fc18ff51ef32712e14b7a1e3b3f4746',
}
PLANAR_PARENT_CATALOG = '137758e18681a7cf33d3ba814cd89eccf5c62194ceddadb627418b3011af02a4'
PLANAR_PARENT_MANIFESTS = {
    'function.finite_sum_v1': '027e281599f920d14738ae8ee3eeb244a5d1ea176ab97cab2b1d53b2021f1eef',
    'function.functional_series_v1': '6dab45ff3cbf461e0557ad576aef78922f1f4d1f52ac1104a43992092c71d7b3',
    'function.physical_surface_v1': '1e62b0cba8d9f227704e49d3ae1aea36b228f662d37a52c773c9c4f809c94a95',
    'function.piecewise_real_v1': '18e8d0d27d0be3a7a2d99493eeab4af4c4cd585b1b453ec971902d84440c87c5',
    'function.scalar_real_ast_v1': '61bd58a2fd4a4f0c98e92d0b0b6114108784b8645cc94a14e734265e1a967245',
    'polynomial.scaled_binary64_v1': 'db5bbd633c7ed31ba57284ab6382a7f6341ee042320fdf0475352223c0124584',
}
PLANAR_WORKFLOW_POLICY = 'core/tcl/native3d_planar_workflow_v1.script_bridge_policy.json'
PLANAR_WORKFLOW_TRANSITION = (
    (37105, '5f459df1fca7e93aa2d0dd82b69116af3a1114fda42c8c769a217577f0436bdf'),
    (37106, '0a69893cdba5435e975cc81d2887acc24d7b429fb2ca624546bf61af7a84a9b9'),
)
LEGEND_PARENT_CATALOG = '13dc3e9f44f302748bead071ed0006ac6683a4729c3efc54c78a6f509d243bfd'
LEGEND_PARENT_MANIFESTS = {
    'function.finite_sum_v1': '1022edb4fdf9c40fc76549c37144db61e86ff0ddefebff54c8416249d6624772',
    'function.functional_series_v1': '387b9832e9e7505f8832db71be0ae6337abef3b45d8923a3e156cd9d14e8efc9',
    'function.physical_surface_v1': 'c7642e768ffb2a833dbf4e7d417f5e7282e25e912954ae4e2d74b18a87c19b08',
    'function.piecewise_real_v1': 'b1062bb73c4b3b23d6d77ffdae127cc23fb65b7b135f9df8bc361c0980655245',
    'function.scalar_real_ast_v1': '329ea0f3c53a4064604d08c7e140164bcfb7105d100263be070dc76899252f6b',
    'polynomial.scaled_binary64_v1': 'a28ad84004f61f0c415551ab80c08f20962dea1a19d8d6a20145be5bd93135f5',
}
PREVIOUS_APPLICATION_CATALOG = '945446609f80002b89aca0f7b395521cbf85a8b3a8f2829ac5feedd271d5d271'
PREVIOUS_APPLICATION_MANIFESTS = {
    'function.finite_sum_v1': '1c06bf36c03063c8ac21fe666e07bf4071c425a93591964653645fbf579a7845',
    'function.functional_series_v1': '00e18c5d07c5c2b50b38b13144215a6485358966530e99fe0bd5689f72e60e64',
    'function.physical_surface_v1': '5e08793c8df61f2bb0a0079c17d179f0c88fa6f5e34cdb64fe7c8cf5a650ccb3',
    'function.piecewise_real_v1': '2dcecc6af22a3040c5f540202b798ec40449195ddf4233c8eb136041b79e47c5',
    'function.scalar_real_ast_v1': '297c7daa1bebdc898448e4b80c24cf9975a1a22b7eb95283ea84d40fa014657d',
    'polynomial.scaled_binary64_v1': '94f83f8e68660e337f3c9462d7de36431ce5d7e34ba1962a5a49b17bff15961c',
    'function.koren_static_6bx7_v1': '46263ceb3e13cfe164b44f27d3503e9c364fb324a3cdeac310a5c3c20f4d6412',
}
LEGEND_PRESENTATION_TRANSITIONS = {
    'core/tcl/plot_presentation_profile_v1.tcl': (
        (25172, '3f46909be8c2a50e3fe22ffc368192352e76fd45227d06b703dc253c76223777'),
        (25729, '74ebda653f2dbc93c2087643ce81bd15aaf773ea4026dfbf3e47728121ccf163')),
    'core/tcl/graph_renderer_dispatch_v1.tcl': (
        (14916, '0c3eb56871364824cf77259f738c80340b36b6fa5100fdb1981ac83fa0228ac1'),
        (15278, '23efd10aa5d6208c101821a7b9a029b960f9e3acbdf6a3a1d664cc0baf5f9d53')),
    'core/tcl/graph_renderer_dispatch_v1.script_bridge_policy.json': (
        (1819, '47900c08fa405d5647a1d6c65921dbaa510b802a692a9e80dfbda9ce60bfe8a0'),
        (1819, '92357a7eddc4bd138b55e2ee852283060f0ac718d51a7e56fe6630e860ed0f7f')),
}
NATIVE_LEGEND_CATALOG = '4c5d6c136a765d063d652e0b4fab524235aa8a89a2dbde8042aadd8b42e80ef5'
NATIVE_LEGEND_MANIFESTS = {
    'function.finite_sum_v1': '3d0f8e71bb926ef0c41048b468ea967730c003365e8830c06240ee8a6e3d5610',
    'function.functional_series_v1': '6bb56fb9e0f88e9d61337f1965ca4193b992ecdb6a9610bc39a9c211d40c4702',
    'function.physical_surface_v1': 'd105f8ae9e99df3feb0a0c1c69f031e1fa53e7d264c0050e3a45820117f73218',
    'function.piecewise_real_v1': '8d9892fb1191078a3524990a2e74c3ec139c7d89e0ed1032b8ffb9b7727992bf',
    'function.scalar_real_ast_v1': 'c8b54d9ff6d6c14c8dc934bbee2dd454ed2fed73d93b38cbda3b92e71a6c587a',
    'polynomial.scaled_binary64_v1': 'aa60b1505867756462d06443a8d7af09d532bb88a84b00e0bf31dc599e764abe',
}
APPLICATION_BEFORE_LEGEND_CATALOG = '73b13b5138d3a723c390e2e3c74c4ab8fd1728a585cb6de2956e1b3fdd99aba0'
APPLICATION_BEFORE_LEGEND_MANIFESTS = {
    'function.finite_sum_v1': '36962d787f615fe1e8d73b46137dc3cfe5a614ad7cd23de9573047b4884596de',
    'function.functional_series_v1': 'adc988d28db787b8164f0e06df45d49da0c04f8a6ec6c7b7beb9c9cae5edb2b4',
    'function.physical_surface_v1': '0799fc9168918d0e13885aa3d13d67825ef2f3355fbccd4b7f0e5f4966dc5578',
    'function.piecewise_real_v1': 'c3881a662c117cc56f04c5db669a532edbabeefa374eca2ed0b3888a0f3bf3ab',
    'function.scalar_real_ast_v1': '5920a9d0b03b84d12cea651ec47ea69248ec257960b074140f596f9a9ea782ee',
    'polynomial.scaled_binary64_v1': 'b2e59c4acec50b736230f9abf09cbb62f76d6ba253010029e934f9b9b2639f23',
    'function.koren_static_6bx7_v1': '4d48b94f066c75c0b29ed5ba9693c5278ebe2b672499742b7db75e5ee69d6acb',
}
KOREN_SHARED_INSPECTOR_CATALOG = '0d19fb9243635ea238fb64a5c203844d15de28a6d9388dbe70bdd92f3bd8c94e'
KOREN_SHARED_INSPECTOR_MANIFESTS = {
    'function.finite_sum_v1': '5770d1bd793b2b168564f41351cc295df7d015adee88e320a3e6d23baa39720c',
    'function.functional_series_v1': '973fe59e2c1204144addcd4c5bd857528b251600e7eae988da3f7f30972b094d',
    'function.koren_static_6bx7_v1': '477070233b5cd4cff1aae2235977705dc6f64197b8ce5944477491b19bab2020',
    'function.physical_surface_v1': '2dfe886662cbc394fc5bf4e08c0f5e46dc761914267e1bcabf0d8ae7d332104d',
    'function.piecewise_real_v1': '94027114bdf0d787843836d24f93e888eb477a94e6d246d17da06214384c0fc2',
    'function.scalar_real_ast_v1': 'c5dfe48e69cc1d4d02b8e5846d0ada41965890539cadc318644c0dc950ae6f34',
    'polynomial.scaled_binary64_v1': 'c67c6662712c8244e31a2a6e5999158840ec922d37105d7cf1845538f3fec477',
}
KOREN_SPLIT_INSPECTOR_CATALOG = '1c5a7f8243aa59baddd6832939a7ffa61d8a880245da739081bf78c6eb5e4c5a'
POLYNOMIAL_AUTHORITY_CATALOG = '4f136a7a83b93d28d36a5c3817e331b4f1b5ce938b9585125cb9362e206556bf'
POLYNOMIAL_AUTHORITY_MANIFESTS = {
    'function.finite_sum_v1': '22e2a3245242624d9a08a45e8a6b7f5863ec3d08ba539a45b1a65074df456b58',
    'function.functional_series_v1': '12f4388bcb62cb60ebffef65ca92ba9dd29e4bc9e8588c695df24ca61c3b322d',
    'function.koren_static_6bx7_v1': '71ea251176e87f2cd42463f717582c89d2b09b2bac223ba6319aeaa6d4fb8978',
    'function.physical_surface_v1': 'a1d18268f4654d2c003005d2ba54fa62e2d678d06659c07deb197c0539ec2a90',
    'function.piecewise_real_v1': '16bd310869a727dcf0703110272c6da2ec1a31fa4589a0c8609a28f3352dfe47',
    'function.scalar_real_ast_v1': '4e532edd03b1990ae64b46103a4df625dcea26df49be377eb0ac61125ebaf334',
    'polynomial.scaled_binary64_v1': 'b0b102565ee04d8d8bbb099974452222e4780c56b31d51c1d6b9bd1a30b3fbe8',
}
PRE_090_CATALOG = '431cc778112e7ea9bff7a2cda6c2ffff1045917806df3dd86395ff2f5a801c2a'
PRE_090_MANIFESTS = {
    'function.finite_sum_v1': '5a5d2a8518c7a7d8cc809196e3e375144a2eb5a9a7d2f5bc518a2e2cf02260b4',
    'function.functional_series_v1': '5deebd9f6e1e5fb6f6ca3ce1ea9fa8c139d5159d1b61650cb850b4b1243d2be6',
    'function.koren_static_6bx7_v1': '4b22189f002afca1f7e03f80e46a2aeba9f7b9bcba8169d1bfa466f0aaaac3de',
    'function.physical_surface_v1': 'ae9c480cc6783bce2689d95e59b6372d7c60eaf9029795d5bbacbe167ad19c58',
    'function.piecewise_real_v1': 'ba07470e1a59e76b2f9eb025c37971fa48479a11b9a043d4c59f23e10ba3a6e7',
    'function.scalar_real_ast_v1': 'd577f7106f2236c06928a7def8b5d9901a1e9085cc1470d77f42d3f857faf91f',
    'polynomial.scaled_binary64_v1': '750b91c498353fb260a7f4b5d233a4b197098758c07db71e091866f4978dfc48',
}
PRE_090_SELECTOR = (141566, 'aa723525802acd27b70fae17046c96bd06e3f7030ca17f435eaee606169cfee1')
VIEWER_090_095_TRANSITIONS = {
    'core/native2d/bin/gx2dtcl.so': ((1794984, '25e74d77f1858512041a75bf1b2e1e0ec9cb821478ba49a55137b40f08834c75'), (1794984, '8b3b8ec52d4c2db58cb4ef8c6598c290a989b5f98285fc0a3e7035df212dacc8')),
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((165175, 'af844456072a3ee28187d180c51ef5f2ad39fc3ece5d46e2910458cc5680ef44'), (165177, '37b3fabda200e8efbcdd1b6275f378d71375e48e308f82304b7fe6de7d032710')),
}
PRE_ANALYSIS_VIEWERS_CATALOG = '5d5dbc3394d4959364fdae6d49c5c35e030633696edbdbca66c6fdddbdd4a087'
PRE_ANALYSIS_VIEWERS_MANIFESTS = {
    'function.finite_sum_v1': '70219671f352809bdb1f093689892af3d148378581abbdaac4dd742295511773',
    'function.functional_series_v1': '075f84a72cb813102993301bd640811359cfbf9dda8b3f13038f0700e74e251e',
    'function.koren_static_6bx7_v1': '5361e4911eff227c7ecef590869345e04da3332e75abe965f10f05087ee1ed51',
    'function.physical_surface_v1': '3c7c36c3d832aa8f9557fd2772d178ff751381d01abb29f34da0e2c873856496',
    'function.piecewise_real_v1': 'a048a4f558102ab47e791f827b1a3359352c40246c997b31ecb9b0358a6a5197',
    'function.scalar_real_ast_v1': '964b1733dac2a3b012cc597364cc781cd2c24c4cec6b223fa37c779bfb37fed3',
    'polynomial.scaled_binary64_v1': 'b598aae6cf7d36fb1fce4d402e715eb5fbde73fed5ddcc383c67885ca9a23d4d',
}
PRE_ANALYSIS_VIEWERS_SELECTOR = (144599, '0d950a0b65c55bd956762cfd373727c73c03e03dd5a51bc8b43d343714a91d1f')
ANALYSIS_VIEWER_SOURCE_TRANSITIONS = {
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': (
        (428217, 'd7afecb968902f96a84a273008ff1c8e5274d0f750e9d1ccf94f6e7284634732'),
        (428217, '25232376a18e160e0acf94b78cd75662caeb35db471b97932ab3dd1b357c29d8')),
    'core/tcl/mathematical_worker_v1.tcl': (
        (41306, '5d80337a708df445add973208a4a3dfbb10dee61625401536c0742b24eaa8952'),
        (41306, '2945c09466969a386961231007595a2b9edbd53fbc3ce908e3066791e43e3a09')),
    'core/tcl/native2d_cad_v1.script_bridge_policy.json': (
        (8094, 'df8bde5bf2dcbb65e351291da991ed5d2267791b0300a8723c0342f2960afa50'),
        (8094, '32ade7677bf4e21702b810b4eb288b506ac12b36c4306081cbf90be0248b63c6')),
    'core/tcl/native2d_canvas_api_v1.script_bridge_policy.json': (
        (103297, 'e14cac3ba3e162ef2a04cb9adb4920f69a7c5b56a4e61bf5e3800f1fb9ac78c3'),
        (104273, 'fa1eb60b726e0113561b9e07ab7e000f158971b9c8ef05f06d5ab4a2c0bbb889')),
    'core/tcl/native2d_canvas_api_v1.tcl': (
        (94605, '382ad66cdce6c5275fc067da2f49402a00e762a22b31af8fb61a1dd4407896fe'),
        (94835, '6c1d4a99a57b245c27a5c369ad971de9ffeac2c80b0cde2414f7a8804c7317c2')),
    'core/tcl/native2d_presentation_v1.tcl': (
        (34215, 'dbb597e3051e84c342d969ff3b04444012828096a2be4a42573aca2a6024a986'),
        (34220, 'ee3548d0c1fd0e085082cdab4d00ba65a1ad2dfeb8cb2b634b192a2fcdefa2dd')),
    'core/tcl/native2d_viewport_curve_source.script_bridge_policy.json': (
        (6976, 'f72dd3fa052b7193f9491937e792f4dd86f20b953107fbf1114f0a9103904067'),
        (6976, 'fdff9831105a6af24c3665b84efa6bc34cadbfb622ec86aaccb32372abec3dea')),
    'core/tcl/native2d_viewport_curve_source.tcl': (
        (11743, '0d18434a4bcdb26cb7e9af09fced57542c9679f5201cb84de77abbf4a6d9ed18'),
        (11744, '26d5d31dc8855428e13e35cbb87a96cd8bfcd087f0a2197fe3b34060b2ee4b76')),
    'core/tcl/ui_field_api_v1.script_bridge_policy.json': (
        (14444, '351f25f6bafbd0f77dfd3ddef71bd12b7e48001304015cb8659ce82385493d89'),
        (14273, '3d339972fb9c69f70eee7dc5b70e16ed401cf7a80430128d139d25f30e6bd8bf')),
    'core/tcl/ui_field_api_v1.tcl': (
        (56198, 'caa00ee4f958110f38a25bd2b7a3aca5ed8986e16cb3ee31bc73a0673a94a1d6'),
        (56867, '5114f1efb7ee76984d15ba8d90f8e77e1d32562c5201ba3ae45d318b1b2e3585')),
    'core/tcl/viewer_gui_design_v1.script_bridge_policy.json': (
        (221519, '4e81bbf21fdb2b351bea50d5cbc270f99f5f4cf9eb2c23676ba04e0fa58713cd'),
        (221519, '26132762e710801e175f1a9cf017883bde44729a7d230178c5535817b92a39df')),
    'core/tcl/viewer_gui_design_v1.tcl': (
        (207251, '523037b4e9818a2202a0d9b56ba1de51111d3b920420f9db5aeb1e9855f65688'),
        (207418, '590c9c7b3f247e926ff99ae594b92f858880b24a121367eef0cfd5eb89b31c31')),
}
PRE_WORKSHEET_EM_CATALOG = 'b925c150fb8e21d212105bae94331951255bae345f7bb0c7171ae580e964512b'
PRE_WORKSHEET_EM_MANIFESTS = {
    'function.finite_sum_v1': '45f76a9645d17afea3105156ccbd329e38369e4d61bf50c9cfc7901ae9613cd3',
    'function.functional_series_v1': 'd9b129aac034e9085418fd767e67b8d73d76ca19e9c654486fbbe12d9e2d8c2f',
    'function.koren_static_6bx7_v1': '7db56c10e63ac0d18755b1568c56f158555495c11c82272958254d983a17758d',
    'function.physical_surface_v1': '162c9203ba523730df77c7ae2582e482146ac59893cd229cb71f7736326ce026',
    'function.piecewise_real_v1': 'cfa6fcf603481440a87207dcf9f5feaa63433e8471fd15444bf6dc52fc836a04',
    'function.scalar_real_ast_v1': '950f802d5a168cc7d93a3ea445b031989bb6fda0705a7e33d54682cb958e1d01',
    'polynomial.scaled_binary64_v1': '0466b49967461d1639556a70f0f928ac143b8427a870240b16ceb6d04eed017f',
}
PRE_WORKSHEET_EM_SELECTOR = (149966, '717cf322a918c38d0fb47ea790dbff130027035f291c50f116ecc691357a6004')
WORKSHEET_EM_SOURCE_TRANSITIONS = {
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': (
        (428217, '25232376a18e160e0acf94b78cd75662caeb35db471b97932ab3dd1b357c29d8'),
        (428217, '23ac67cbf02bd4a6a85940544f84c91b75d3bdebc5630a933a014ecefa405215')),
    'core/tcl/mathematical_worker_v1.tcl': (
        (41306, '2945c09466969a386961231007595a2b9edbd53fbc3ce908e3066791e43e3a09'),
        (41306, '5122104c5c3ac31934b066341eeefc4fd942354cbeb16e352dec6f9524311446')),
    'core/tcl/scientific_history_native.tcl': (
        (34478, 'f96755092b17f1afaf91fb6a504bd4984d424589542db1677b0103090fc0179f'),
        (34673, '6b24a04a36493fe29ad72d53cb92abb20f6b860775c792d28798bee9b4274a68')),
    'core/tcl/viewer_gui_design_v1.script_bridge_policy.json': (
        (221519, '26132762e710801e175f1a9cf017883bde44729a7d230178c5535817b92a39df'),
        (221519, 'dc19acf3bf78fe05a87f393be26a82bc1ae614a798d73e019f96fd6c9fa604af')),
    'core/tcl/viewer_gui_design_v1.tcl': (
        (207418, '590c9c7b3f247e926ff99ae594b92f858880b24a121367eef0cfd5eb89b31c31'),
        (207428, 'bfab85c0a0ad1d878b21fd5876c69b5b4b5cefd2f664837f9d4a9b124d51a5d5')),
    'core/tcl/viewer_gui_em_v1.script_bridge_policy.json': (
        (3706, '6874af22a160ad56540d57e1c0c4fb24131c88bbe96c8b2b53caffa76d3c791d'),
        (3706, 'e2543cff306c22c0e2f949f9899ac8087dd2c14fc3aa00cafc3363ba35b397ff')),
    'core/tcl/viewer_gui_em_v1.tcl': (
        (39122, '6b17bfd543baab73c115bb1be82351d4500b1fcbf9eddc48274f63129d600b8e'),
        (42687, '9ed52bc43576d28f13fa7599a7afc338e03272da0e4892063127e847c733fbfd')),
    'core/tcl/viewer_gui_host_api_v1.script_bridge_policy.json': (
        (39042, '3efd96a9e90e8ec2de4f5519ea3c056e7aec67236c8b10b75b1d7a82f47304f6'),
        (39042, '9ab1d8485b6a0d11ed195c8d6f34d03e5608f7cb90c63346cc788ae628e336a5')),
}
PRE_PROTECTED_HISTORY_CATALOG = '2ac7f3dde2633f07d6ae9b5e1b8460765c775335bdf933a23e8d46729148c246'
PRE_PROTECTED_HISTORY_MANIFESTS = {
    'function.finite_sum_v1': '99d33ad1acf32500978831b823961e2f8be34d45b7209ed1433a9b0e2f37afb3',
    'function.functional_series_v1': '7c6cf0da413e1da49f6002b292866f6aee0de1b48ca03f9cf36628594d2fa967',
    'function.koren_static_6bx7_v1': '83099990a3e13aa65f8dfb440ad54decd698ee98bb4a96a2951110267ee647a9',
    'function.physical_surface_v1': '7d7f59225f64584f79f16fb6003907f4c45e875739f0d2881d8a8ac338f4be60',
    'function.piecewise_real_v1': '7a808787c3cfedd1c1b9e4e1a4ad074295c04ce6935286805369cba2c35abfe4',
    'function.scalar_real_ast_v1': '3951aa62189ac0520c520ba6eff84103c783bc396b3a59debaf99f65c750756f',
    'polynomial.scaled_binary64_v1': '18bb16a57114bf52773ebdce51f1ccd22369454c77274a1341ed9951f849f7ea',
}
PRE_PROTECTED_HISTORY_SELECTOR = (153400, 'c4e2030948f3b33ceb601ec5ff1531c7df51af98603b34d8af1679ff62763930')
PROTECTED_HISTORY_TRANSITIONS = {
    'core/python/native_workspace_portable_v1.py': ((7265, '6532d50aa3a4b6db8e440b47a5fdc753f646b998e2190f5e6f9666b87a912d23'), (8460, 'e67ef82c763e8fadb4a661a2f6e11fff9849f8e7b9f14cdc01812de034b1eba5')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((428217, '23ac67cbf02bd4a6a85940544f84c91b75d3bdebc5630a933a014ecefa405215'), (428217, 'dd34953bf48e05a789dee19591ab12e619d2e1bd25d424cf7c4b32f38e81c5a5')),
    'core/tcl/mathematical_worker_v1.tcl': ((41306, '5122104c5c3ac31934b066341eeefc4fd942354cbeb16e352dec6f9524311446'), (41306, '4236b1b62993c10f43d43c14ce2b482955cd02676b6f14848ad02ebdc3997067')),
    'core/tcl/scientific_recipe_history.script_bridge_policy.json': ((118236, 'efefd67e94f8760b948915e1f79e5b33ea5790f7af4273174d4d6ea57aa944be'), (118236, 'ecbe173a1b5084847c63b2aea22a79a0d8805eb87b958271063188ac69cf8374')),
    'core/tcl/scientific_recipe_history.tcl': ((39121, '825b5143eff817689fd52ae53bdab0f3827bdd013aa394e5e087cbddd94f9abc'), (41151, '0b3a28d295c6a70659ef6b8cdd66297dad35d96efbcbd5cba40005a1362e399c')),
    'core/tcl/viewer_gui_em_v1.script_bridge_policy.json': ((3706, 'e2543cff306c22c0e2f949f9899ac8087dd2c14fc3aa00cafc3363ba35b397ff'), (3706, '5538807cc2777372c05aa7d3c2394a09e7603a268f3b2fdbc15d1b41511c3da1')),
    'core/tcl/viewer_gui_em_v1.tcl': ((42687, '9ed52bc43576d28f13fa7599a7afc338e03272da0e4892063127e847c733fbfd'), (44079, '5fb78586dde94e0821343c8b93c2a4717759925f11219ffa770bc85e3c35d5a8')),
    'core/tcl/viewer_gui_host_api_v1.script_bridge_policy.json': ((39042, '9ab1d8485b6a0d11ed195c8d6f34d03e5608f7cb90c63346cc788ae628e336a5'), (39042, 'dedb2769ddad16d0b4c0f67603a1035cbb2f19419138c848665b0b7b5f2c0c69')),
}
PRE_LIBRARY_STRUCTURE_CATALOG = '00f14e4b5c2d61796281856a4ff56511f318172d16629710672fc5e5b35e2806'
PRE_LIBRARY_STRUCTURE_MANIFESTS = {
    'function.finite_sum_v1': '7a81ed3d2c1113a483cd80400aa382097f8fddb98a9fb5afa43f630e71c2456e',
    'function.functional_series_v1': '24b65a662eeec2dd9e511df67a638d47d4653529996675d2b49fa78e0d36d09e',
    'function.koren_static_6bx7_v1': 'c6455c01cb509d47fe0726082359191b2ee56a7452c545ec1833f24821eb8ef3',
    'function.physical_surface_v1': '642027f3cbad13c4e30c17a344468f4601fb242a6495a57cdcc24b65359b8ebf',
    'function.piecewise_real_v1': 'cb9c1cef83143c02392fcfa9e78ecdaddedaeb24f9b9f3309c79a02930d143d7',
    'function.scalar_real_ast_v1': '82127ab89350e2212d17c0b7dbcde7572b9b6212f51825a3cb5d6dacca212337',
    'polynomial.scaled_binary64_v1': '775cce53ddd1bd10e991538d7381b421f787871c863faed6c934a3a61ab9ecb1',
}
PRE_LIBRARY_STRUCTURE_SELECTOR = (156495, '1641f8db593246cc74c4a9ec40886ab6e1b4d640b441cd499f86239db1c0da46')
LIBRARY_STRUCTURE_TRANSITIONS = {
    'core/python/scientific_library_graph.py': ((64238, 'e46a2c1951246383c1e03b5e4ab9c5c5d547d4c4e6df716ade1be47a0d9f1f41'), (65243, '72442719fef5c982cc2fe40a3f301d0692e2be2802f8d1e14ebf98aec147dd7b')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((428217, 'dd34953bf48e05a789dee19591ab12e619d2e1bd25d424cf7c4b32f38e81c5a5'), (428217, '52e0289ecdf0628b2901de1c7201fbc1bfa1e4c5cf5c485f74b62800e6adad8d')),
    'core/tcl/mathematical_worker_v1.tcl': ((41306, '4236b1b62993c10f43d43c14ce2b482955cd02676b6f14848ad02ebdc3997067'), (41306, 'f411289e42a1513bbc85a5363a823f99d1a49207346f8c474d3631566ca9f9ce')),
    'core/tcl/scientific_library_browser_v1.tcl': ((126396, '323ad5374615aae731a7c10bc123ef6f4fdf7aaafa51f903b233d12ca82c4cb2'), (127371, '4d83dfe2c3e04fa80e351832d9daba85ec0b2dab5f5cf2fc07e11305e5d465bc')),
}
PRE_RUNTIME_CONTRACTS_CATALOG = '585c09aab040a9fee529b123823f7104b7734f74586d0b2339e75734cd8b3a20'
PRE_RUNTIME_CONTRACTS_MANIFESTS = {
    'function.finite_sum_v1': '9e0c6a2ed1a9e498b52823f937c7570e6a2648d06a3aad88f1906e31ab8a01ac',
    'function.functional_series_v1': '479dce8c96671bca86908ea11daa36cfe1ef0691cdd0add0e70ff8fd263648c9',
    'function.koren_static_6bx7_v1': '2e071ccd2a4c930b418e515d8a072f3b15247259d90241a3337326280af6700d',
    'function.physical_surface_v1': '0560dab37d99d4ebd3d9df0ead2e5e871af4ad541a50118ef61763d0bd6e18f1',
    'function.piecewise_real_v1': 'dc533600eed8290664f72a73fb5b71b7baac8df79e99a57c93452eb2315531aa',
    'function.scalar_real_ast_v1': 'ccf5f7202cb3a141a74449ed1cf480a617dc87cd69c99d8efd7db26d8c8bb9fb',
    'polynomial.scaled_binary64_v1': 'a107573defbbe55e0dc62cd5f82057f775657c55b8d488421d337a8bba2ae0b4',
}
PRE_RUNTIME_CONTRACTS_SELECTOR = (158741, '58bf99d7a9a249e57e319528600cb833e280aab561b3b940879ffdb78075ec27')
RUNTIME_CONTRACTS_TRANSITIONS = {
    'app/gui/configuration_contracts.tcl': ((11246, 'cb76abfc408f9d3e0b13037136025a707b3b794228a5a950ef9c6567e1d3cef3'), (12272, 'bb989da45883cd785bca3fc81b6524243fd547ad8a522dab20f2b566b48cca17')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((428217, '52e0289ecdf0628b2901de1c7201fbc1bfa1e4c5cf5c485f74b62800e6adad8d'), (428217, '269127e70e73caa7e9602cecb5c2ff70661b3d36e5ceed7c79172666a4833e84')),
    'core/tcl/mathematical_worker_v1.tcl': ((41306, 'f411289e42a1513bbc85a5363a823f99d1a49207346f8c474d3631566ca9f9ce'), (41306, 'ff70882b2823ecf04f8dae30607187e1353e4a06a65b063dd15893bd4fddb8b8')),
}
PRE_WORKSHEET_118_124_CATALOG = '6b1b90dfec86af1fe58e37f4285bafdcc4ec5bed7ae7c9d39f673d436e5d28f7'
PRE_WORKSHEET_118_124_MANIFESTS = {
    'function.finite_sum_v1': '94767f1c5d17002ed36bb1fde5f8b9dc1808a34d458283b76c231216ab8bb690',
    'function.functional_series_v1': 'd33150f42a2b56595f86544bc9e7144dfc5d483700060a894b39d53f81c86f4e',
    'function.koren_static_6bx7_v1': 'ea815365154c73cf54db7eb73510636d8fbc752509a5855b53053e28c1d4e894',
    'function.physical_surface_v1': '7923ad47bf0eddea572179f6e672c5af5327a5a41ba26c4659781196d5f49c50',
    'function.piecewise_real_v1': 'c43548f28de37d0e1c2e5524bbe2a3a23dad1ec3e62c6c91205521caa6cdea4f',
    'function.scalar_real_ast_v1': '5f426f06d3306351cf4e5e41db14a8428633fed55011a6f2551c30fd1a89482f',
    'polynomial.scaled_binary64_v1': '393747a18b719af4d28d3c8d9ad043316bfb3613b30761e513edacdd81854f5d',
}
PRE_WORKSHEET_118_124_SELECTOR = (160775, 'ef196b22a7eafcc2d42bf111f978a3316f43ad43b8f6baa24c5b887aaf834cec')
WORKSHEET_118_124_TRANSITIONS = {
    'core/native2d/bin/gx2dtcl.so': ((1794984, '8b3b8ec52d4c2db58cb4ef8c6598c290a989b5f98285fc0a3e7035df212dacc8'), (1794984, 'b9c2f275c3818d5ca18b889b27f3302bca5aee574df7304e6bb1cb560ad63e91')),
    'core/python/scientific_library_graph.py': ((65243, '72442719fef5c982cc2fe40a3f301d0692e2be2802f8d1e14ebf98aec147dd7b'), (65495, 'f3a24c46098f0ae7936915d5171894bffcaeea3b795fc844fc00ac72d1cc0661')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((428217, '269127e70e73caa7e9602cecb5c2ff70661b3d36e5ceed7c79172666a4833e84'), (428217, '4fe6823c764e0e8063ba7476ae80323038da7582dce19176cbb0f3a2c2245bab')),
    'core/tcl/mathematical_worker_v1.tcl': ((41306, 'ff70882b2823ecf04f8dae30607187e1353e4a06a65b063dd15893bd4fddb8b8'), (41306, '94f378974e07e07cfbd38cb4d62c6b149272ad38a3830ad0d64592ff75d6f6ce')),
    'core/tcl/scientific_library_browser_v1.tcl': ((127371, '4d83dfe2c3e04fa80e351832d9daba85ec0b2dab5f5cf2fc07e11305e5d465bc'), (127523, '615211af469f5023a3d15631bf186dc6dc718e0bd13d28c73ab3dcb71213fcfa')),
    'core/tcl/scientific_library_manager_api_v1.script_bridge_policy.json': ((173873, '4742c5bd444b1278181ec7adf704d471e1389d0f45fdd415ac41b4aeb57d9b2e'), (173873, 'cd088a486a4aa8a7771dfdff3318a7851b515ff97e4c556997e6527e94bf5668')),
    'core/tcl/statistical_result_semantics_api_v1.tcl': ((222854, '9b4d534dd3aa305e61fb055c085fe97b260fc8adf4208e233a698bc9951cede4'), (223359, '79ba26826ed3aa7cfd4532f7f58c9c2da97fe0a76e9e1c7479340b6727d231df')),
    'core/tcl/workspace_statistics_codecs_v1.tcl': ((27773, '9859c1f14cee9bdf42aca8aad3b16fa0cafe00a0b6d1991dac4285c7bd1cf538'), (27846, 'cdd386ad0800f40d439c60c2e975ce932efee2f05a49e0bbde4a4d06faa62404')),
}
PRE_PLOT_FAILURE_RECEIPT_CATALOG = '4220777ca9d40347008cfbe897d18f076620b61baa170320eff93aac728464e7'
PRE_PLOT_FAILURE_RECEIPT_MANIFESTS = {
    'function.finite_sum_v1': '37c5f106b5c51b512c25ede052d516aa73bd19a1087b6620b13cdef0629807a1',
    'function.functional_series_v1': '256be6a5e9cd03fcb45b2fe16df406226d91d3772c9ee82c41fc4480d1a70215',
    'function.koren_static_6bx7_v1': 'd972a7a9a5e417ef621b71ca2ca730ef334a747e418b83412d7c885d7a15a7cb',
    'function.physical_surface_v1': 'a010b8adf32b87ab501fd6246858551f9ada23b332e2af8c6de4dae7c1dc314f',
    'function.piecewise_real_v1': 'c636d34fb64bd49601f46062ab90b05d5ba95c4b03186b50e2801673b36cf593',
    'function.scalar_real_ast_v1': '9d76f991b3c080c216b7ba0643c8d5dec198a7bfb4b8e6c53ac9fda3f6080737',
    'polynomial.scaled_binary64_v1': '43d4a78b74013305d9eefeafe793284539683af74862bd8b5c9fbf39eb7d71b1',
}
PRE_PLOT_FAILURE_RECEIPT_SELECTOR = (163872, 'a845c157f5777eac74b8ecce5c8feaf40321cd3a8ec9aa77e81bfe9b79c12c10')
PLOT_FAILURE_RECEIPT_TRANSITIONS = {
    'core/python/gxtxt/__init__.py': ((18284, 'e1ed9a7df4938ec62ee665a99602990665880abbb40c4e4a97ed1ce9a769c8a5'), (18526, '72aec5b69056dc96085dd7e605f13f6e7963750b54ada184ebc0387dbadc52c6')),
    'core/python/gxtxt_script_bridge_server.py': ((65382, 'b036b0e06ece06fb7b8d806536c2192230a89d8955131f965244cd255f3b96b1'), (66112, '8ea749cfa9204c689e5fcdb7d8b0303e02c48997ba8d3ed9bbca0609e1551480')),
}
PRE_NATIVE3D_FIRST_STORE_CATALOG = 'c139ee65a78f303d0284c9550641c4e5962e395c329bb8deb72153eb1582fd23'
PRE_NATIVE3D_FIRST_STORE_MANIFESTS = {
    'function.finite_sum_v1': '5415498ac748521994094d36e8aff27ff43ba87b1063b2682d816541d4f6501d',
    'function.functional_series_v1': '2446db6da8f640879bfd096ba076f4c5cd4509f4fb1d21ef1a61a8016d3910fe',
    'function.koren_static_6bx7_v1': '8eda38df77d17153a4d80b44276087cdec233ea23706677d134788ece4135268',
    'function.physical_surface_v1': 'c29fcf0e7f49ef15bf3a4d3f75b571c8333d184f7d1f6fe40784d8b6f196b9dc',
    'function.piecewise_real_v1': '69409613ebf05f23375bfddd4f29293c750a68e54f8de361ce9ce80bb3d8ef7d',
    'function.scalar_real_ast_v1': '7f91878b8545cbaf99e85da22fded603607ec4173250ff439e60c9a1e4abd370',
    'polynomial.scaled_binary64_v1': '59d76e2776db7ab075d340377952e1c35d0f621b237eccda6838fc9947dede1b',
}
PRE_NATIVE3D_FIRST_STORE_SELECTOR = (165719, '5f8a238fab5b0fd065f0efe86e3dcdba34002a5cd94d3d40a3a9334f604aae4d')
NATIVE3D_FIRST_STORE_TRANSITIONS = {
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((428217, '4fe6823c764e0e8063ba7476ae80323038da7582dce19176cbb0f3a2c2245bab'), (428217, 'dfe3d9bd490c6386ad07cff677c24083648c0a214c87b51332d926178ce3ec77')),
    'core/tcl/mathematical_worker_v1.tcl': ((41306, '94f378974e07e07cfbd38cb4d62c6b149272ad38a3830ad0d64592ff75d6f6ce'), (41306, 'b6c68ca456bdf2c107c51804bb893a7c4c7fd60d4a5bfe86d2dcf3783a673c63')),
    'core/tcl/native_workspace_api_v1.script_bridge_policy.json': ((23116, 'a8eaa199e7c2f11b451fcc56ec823675ca1c18414c11df9328c39ad654ceaf19'), (23116, '4f9f6507b75b89fbae29e1f09c3be8c4a0cacf66b889af604c5a3883da722f83')),
    'core/tcl/native_workspace_api_v1.tcl': ((36832, '0e3fa5442958387b2ad7a4e0d89500f687ff51cc2f3dfb0cac37e803b5f89c86'), (37881, 'dba6fab97e284fadf8b374ee099526762c0dad531912bd8cb4aabf90385a4442')),
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((165177, '37b3fabda200e8efbcdd1b6275f378d71375e48e308f82304b7fe6de7d032710'), (165177, '720bc06a3832cda5ed0faf5bd3d6d286f6183ea45b14a8bc03ba1f2342298cee')),
}
PRE_TRIG_ANGLE_UNITS_CATALOG = '391116eac14a984d8623d781cba0c01ce429de07661c2c889c8bcee2f08db744'
PRE_TRIG_ANGLE_UNITS_MANIFESTS = {
    'function.finite_sum_v1': '4bb88f928551a7e1ba5e38551c0be256b3ad392feb27d645269be9d58a904cb0',
    'function.functional_series_v1': '321024ff3d62a3454dc67a9095e7a05188c58224b321d2dcb8b549e41e3df93c',
    'function.koren_static_6bx7_v1': 'e659daea13bb942a8d14b95f67c769a15e6c394b60cb777f5e6344050de8e863',
    'function.physical_surface_v1': 'f8be8fb723e4b67d2340c264984361e2395350bda4c159d47a306f9fc687ec63',
    'function.piecewise_real_v1': 'b1e51304600a617af829c20bf99c5559dcb4fdd1dc7b0180952d59d4216b831c',
    'function.scalar_real_ast_v1': 'acf653ce472ce988704b482c8e2108c233ea27365d95717113559fda13aeb9d1',
    'polynomial.scaled_binary64_v1': 'b52a4eb8376de2f3bdbd36168dc28272f198f7a840a5310a684307e4fb6489a0',
}
PRE_TRIG_ANGLE_UNITS_SELECTOR = (168261, '9187cd743d3a549a97e5949e2e4afac24ca504ba4ada74a759d346f52af6ed9d')
TRIG_ANGLE_UNITS_TRANSITIONS = {
    'core/tcl/unit_registry_api_v1.tcl': ((33053, '1a388520c911ad336bfe777dbd77256fadb1b50586ebf77ddcadc42d0afb26ef'), (33387, '9940bff446813198c633d3700c9b2c2c9a5c1714ac6408a6cf01564212dd9d7e')),
}
PRE_WARM_GRAPH_DISCOVERY_CATALOG = 'eef0c5846f07e3370e1dc4a3f0c2500870b15668a581cb9e8c704d82effbc007'
PRE_WARM_GRAPH_DISCOVERY_MANIFESTS = {
    'function.finite_sum_v1': 'bc6c14c5ec06456ffc181773ea1f2ae62cdbb4677f43d7f67b195fbe4700b205',
    'function.functional_series_v1': 'e2aba781f9d8b3395a69ef56cfb9ba137b614bc8d5d66b17b4392d829eedf6a3',
    'function.koren_static_6bx7_v1': '1838ed665cb097f3c15c609bae3c9b1c1466f1bf7911bd24793b0184e73e2c3a',
    'function.physical_surface_v1': '9192313268390990ee671e7dec178d816f2e5ac42a5ad42279bfb93ba539c8a7',
    'function.piecewise_real_v1': '387931243436c004c86bf27c409dff73c58a6294a40637343bcda10708aa5e39',
    'function.scalar_real_ast_v1': '28913c226fbaa133f00a8e51d6f788ae4dd2cbb405c58730b42260a8542f2e64',
    'polynomial.scaled_binary64_v1': '56d36dd4d4a678eea0690ce00de4cd9017c6402d2eaff9bda213f2d274ef71e1',
}
PRE_WARM_GRAPH_DISCOVERY_SELECTOR = (169859, '8bb45a9508f1255a16d4b61ce6155746b3328446cd10474dd4f235c3c029ac22')
WARM_GRAPH_DISCOVERY_TRANSITIONS = {
    'app/configuration_manifest.tcl': ((18248, '89c4fc4cc57b12331ed5cd32d8e9df6f6fbb5480303ff6cd39348ce7b672090a'), (18471, '1aa79bdf43bccf2e80246ddcb9620063e5ba1f41a837928e26176b75304aa992')),
    'app/graph_browser.tcl': ((43926, '657f6a196362773d50c587a411e46678d8b2a9b13c834b8882a66059da8db822'), (43675, 'd2b3a294ac7c934ea4401ea25dc04e7eca4328f7f86e0c96e7a35164c110dc61')),
    'core/tcl/graph_series_api_v1.tcl': ((38234, '73e16f24aefe57e24f7ff6997775b2f43ab256f2f592b8677b22cdc6f98e1b67'), (40066, 'b619ac1b0f6883b7002999f069a97a4093a69b26c7c96d441045a059e6f5654a')),
    'core/tcl/graph_workflow_api_v1.tcl': ((53588, '1d960b35f0c9ad486c48828dd0929bd32ee3f5386c37861d9e94f222fd235197'), (53778, 'cc957d6aeb79613dc4061ce40a30be4b046dd50ecb5c68e11d10940632ce03ca')),
    'core/tcl/level_scale_api_v1.tcl': ((10382, '00b2edc56fcf556bcd3ef5f77a4beb363a0607115a3910ee597db9d25c295709'), (10466, '95f80366dc402deb989a9288a4c288a267c49b344ed03fe720b83719346850e4')),
    'core/tcl/module_api_v1.script_bridge_policy.json': ((4602, '978b1a803dc399a4fd686759a82e6c53c5d609a8bf97575f18c868f1e96ab65f'), (4602, '4cab806a8e438b3975194c6ebd44ab6736310edf89c12dbcab1d24eba4480a5a')),
    'core/tcl/module_api_v1.tcl': ((346059, 'e3e2433904af08c1936e8a1f5110174421d9cb788fb15104969fa6bd2f9d2796'), (346181, '0c8793b3a00f170a0914fb4cee0030661d448c68aa854a75881d14e1422c104b')),
    'core/tcl/plot_module_variants.tcl': ((95227, '1f53061f703c8e76dedbcd4b924891acc55505802cf9ca3b7be0343e37485c0c'), (110242, 'd5cb4fc0976578d9da9b2154d263a301a1d0b8973ed9024dd6d78f4b83391533')),
    'core/tcl/project_experiment_management_v1.script_bridge_policy.json': ((18051, '4073a79399d7fb506a009d733c1cc7d7531a7691f373de812bc401836dc26cae'), (18051, '2c9cc20b96cbfae12e58bb2099ad3ef52e7696f4d87163b7d42e09711226d545')),
    'core/tcl/project_experiment_management_v1.tcl': ((48508, 'd86ec47e2090eb38b1b7a8e88dcad368b4f339520c2fef2e1f45415cc9cebfd2'), (49033, 'd1f1e9037e11e9998eaa8770af9f286bdc9f370a21a05eb2444dea2acb1539ef')),
    'core/tcl/scientific_plot_framework_api_v1.tcl': ((64439, 'ede410f4c2556eb56bd506edcca9edc9d55954e78e67aff51a20c8ece16ea565'), (64631, 'f5d294452b67273f3bdd7bf8c63beb0f49ecb61c13792d36542d5c0cc1ba8ab6')),
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((165177, '720bc06a3832cda5ed0faf5bd3d6d286f6183ea45b14a8bc03ba1f2342298cee'), (165177, '7488124f8de85e64415eae7e329d9b5de1e7497c8e439c71b4251100a592d0af')),
}
PRE_CRYSTAL_SOURCE_BINDING_CATALOG = 'aac2f62596b279031b4640bea9560e13e8b691b9b892913e91548417b00c3d69'
PRE_CRYSTAL_SOURCE_BINDING_MANIFESTS = {
    'function.finite_sum_v1': '102a092d1981b46a108b91adbc01a40db343dc25c1d5e91f380b5f7740a8d972',
    'function.functional_series_v1': '48f9dbf6435101805c4b7c6add65cb84eaf9106a59e8c8a400867053a9a77bd3',
    'function.koren_static_6bx7_v1': '49a1097326522a91b61112f04e0cf582357a4a8f371bcde8a46b89d459074272',
    'function.physical_surface_v1': '437a714d6cf48badafa042819aa00d403f397508404f20e303f7694e2dbe4708',
    'function.piecewise_real_v1': '7007cc2da441304017a71d03ef2c05c3a294dfaeff14df7323bf42ddaabf7928',
    'function.scalar_real_ast_v1': '9e5452648ceaa82d92958f3bb17ddfacc90c76c487c85773791b522144ebe281',
    'polynomial.scaled_binary64_v1': '9600840bc94774671aefaa0258fd89bfed2000aac42d5ce887bc975c2093012d',
}
PRE_CRYSTAL_SOURCE_BINDING_SELECTOR = (173774, '9cb7742254c05d4f9cec685c762d6c78192454163f85bf347f727cbd67e1816d')
CRYSTAL_SOURCE_BINDING_TRANSITIONS = {
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((165177, '7488124f8de85e64415eae7e329d9b5de1e7497c8e439c71b4251100a592d0af'), (165177, '6f62f4009a9b784937375015c09b603727d76cbedd2daf7333345c30488f5e52')),
}
PRE_FOURIER_GRID_CATALOG = 'd12a87ac27c80ee9037c0010550cf3b8eae22245d2242177f307695d68662655'
PRE_FOURIER_GRID_MANIFESTS = {
    'function.finite_sum_v1': 'a9a1dc1207cd6c05ec4c4bffc7908de56cb2315bdbc67e46388f5b13036d0c6e',
    'function.functional_series_v1': '78c0375d0dc279bbbd677dfbb900b6a1ad2d8bc0af876978aacd375b0bb4c151',
    'function.koren_static_6bx7_v1': 'f760858e6826d139b4086aada5a6b44e2b70723cece7bfae70e07e401afe6b33',
    'function.physical_surface_v1': 'f1f55096d177f1284d938af429e6b87495232ff3f7736e09f0d0f27129380bf0',
    'function.piecewise_real_v1': '29a3d0353713a06c9c0fb671c2519730e6b3ac8c0eaf96c88bc0da7823afb38d',
    'function.scalar_real_ast_v1': '6f96e872ce43b6f298f3763fd89d777268d0bbdf8b15030e61ee06e877cc08e7',
    'polynomial.scaled_binary64_v1': 'd81a85e680158b1cfd172122b7e46368ace92b0c640eb0dcb0880e91d9e0fa64',
}
PRE_FOURIER_GRID_SELECTOR = (175496, '4804d78285652033c95badc6d1b17813940c78e716405246a438317443c39c59')
FOURIER_GRID_TRANSITIONS = {
    'plugins/modules/math.numeric/CHANGELOG.md': ((37223, '8a53c83996dc7654ca762229b8b2a340a8c08d599e4aa8cb9c9bd31add53a8e2'), (37442, '91aca4694701b974c48ab764db0a990eaaa9642de870e06978ac347b587bc4e8')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182'), (14312, '0e1a9494ca99594f1671a65f391b0c3f4ac252e13070cd88a64af052d9165345')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182'), (14312, '0e1a9494ca99594f1671a65f391b0c3f4ac252e13070cd88a64af052d9165345')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_curve_models_v1.m': ((14150, '8badd5c52d63a560f6b1146cee32a3cceae5ddba73eb07fc72da8bdd53cf2bde'), (14208, '5f2d0f3d5477bdcadf159c64c7b4316a8b527164f1962c92a063c52d5df1b9af')),
}
PRE_JOB05_VIEWER_UNIT_CATALOG = '3d1e3cfcebfbd9bde1b143fac20ed4f0832cd44ca5fb10f7c02f1351d5e8d488'
PRE_JOB05_VIEWER_UNIT_MANIFESTS = {
    'function.finite_sum_v1': '6fb0a8c5057e28af8310391c7b31143ba31af83edcca02fb2b176fa2918e476c',
    'function.functional_series_v1': 'da975d0c76a277ffb16ae48c4f408c1f999e23547f2bb8f8486dc32818f46a03',
    'function.koren_static_6bx7_v1': 'bd8809acd2e5be585ed0de669bf97623fd2027ff0b28eb2199e4feead4bf2855',
    'function.physical_surface_v1': '5e516e63867850f5bb45a54d4cb66d13dab1139a357db0d7960fde68231969bc',
    'function.piecewise_real_v1': 'e81c0d51ba638af303a6a6c855fcae839e2ddf0b28ae51bcbc787e0843c2e540',
    'function.scalar_real_ast_v1': '1c889d4bd9881d0dfc7485404338fc717b3c2363f9300411b88e5657f30bfa87',
    'polynomial.scaled_binary64_v1': '4a98777227e4f25ece688489ba3d224c9ea865f820d220e4d1379899075286df',
}
PRE_JOB05_VIEWER_UNIT_SELECTOR = (177699, 'e3190e2730d07c29b530459ce7b0e8e5445953d32f5b82fde3c0b7ceee05f4e1')
JOB05_VIEWER_UNIT_TRANSITIONS = {
    'core/mathematics/unit_type_semantics_v1.py': ((17869, '950f29c0acc38476fae2956158b65289fa7c68ef9e91b95b7c5b0f770f4adcca'), (19920, 'd1a000038430fbc244ab6acf13dcc3584b86365a03dd96c2042ba653199d27b3')),
    'core/python/gxtxt_function_execution_v1.py': ((29094, '609ded85705416d135d6c2a33dd35f6b855451e146d669df3bd4605ff7de395b'), (29099, '9bcc178cecb46acadd862b9764e40428a63d2fbdfe7579ef0029a40cc065a98f')),
    'core/python/gxtxt_function_object_host_v1.py': ((32245, 'c11e683c0a2113949bd29062804fa514e62024d23e51233e5e02f5032360f1af'), (32456, '11cc14f89749291a2ab522fd45741fad8999c416c9555d2834e79019c193cf11')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((13861, 'c72e9de08ff903cde3f1c0d7fdec5d7db6012da43423332bc1e7e9e0b1a875c6'), (14078, '5e1e8efd79ace6f8480893b54e85e47ce20806b0628edeb55525d9635db9c6e3')),
    'core/python/gxtxt_koren_static_host_v1.py': ((12797, '1f688091164ced915af7b1c543e19c6181991368f5b2c77a7526276c49a030d1'), (12802, 'f6ce3e87974ef7b7bd9a82827ed241e11bcb95a3f63cb1afe43849bd1e509931')),
    'core/python/gxtxt_physical_surface_host_v1.py': ((21874, 'ab66fc9bbf8bbc4eb452ccb6b34d2ff0d46b1c4f46139705dc8db55a9472642d'), (21879, 'f52617fd61c135e745e318e1412fa7ff032547b58af465e4bcf6a64d2200efc2')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((38040, 'ba17fdebf3f5d7d3d3106d21f1366be7a9c1a24cf8dd785bb58e4b07dafba651'), (38045, '41f3d2350f61d9b3d15cf5fa274c7ca26eff99154383f576340e9cb8965831ad')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((428217, 'dfe3d9bd490c6386ad07cff677c24083648c0a214c87b51332d926178ce3ec77'), (467048, '510818e79c5f66afe71753aeee12b69173f65986b1785f842608a6601538d50e')),
    'core/tcl/mathematical_worker_v1.tcl': ((41306, 'b6c68ca456bdf2c107c51804bb893a7c4c7fd60d4a5bfe86d2dcf3783a673c63'), (42064, '6c5495899a7e33ddd73676597f07346cd1dbb5f9b4ab14ba8cf39f9c54f83886')),
}
PRE_LAPLACE_PUBLIC_CATALOG = '5504042020b0c1fbd3b316d9716d65f15386577adf91c5e64dafbb3b491ea364'
PRE_LAPLACE_PUBLIC_MANIFESTS = {
    'function.finite_sum_v1': '3f29d268336113b850c30683303472497b98e407719ccdc78ef5cfbe08485c70',
    'function.functional_series_v1': '4fb7a605add4a953790d57a997cc2d83bf08ac80f39a90d4e05a5540bf73f8e8',
    'function.koren_static_6bx7_v1': '68d1627d34525515922e5460678f992f93154bdf547ceb29a9c156859ee67b75',
    'function.physical_surface_v1': 'c3e7e4d14603bb63c179f2e5fcff52f92451e47448fcdfb363cb34ab4b0483ad',
    'function.piecewise_real_v1': '019cd0026de1735bd1cb13e917dc261b4f7ad0e8c203b8a7a98201d9357885a8',
    'function.scalar_real_ast_v1': '597d3e502c1d965c1208edb16cf4feaf6cb5ba79db137240e19bf0091304337a',
    'polynomial.scaled_binary64_v1': 'a10393ed1dbbdbe82b5d6b73c8a01062914daa58a5665ad864639942cd4e3a8e',
}
PRE_LAPLACE_PUBLIC_SELECTOR = (183078, '338981d42d3a5340e2d1c741ea3d6e4827fc6029797412b934e41c3f4f21e2ac')
LAPLACE_PUBLIC_TRANSITIONS = {
    'core/tcl/dataset_preview_paging_v1.tcl': ((18246, '9f2fe44c688fff43814eb6828ae537f86efcf97351fd346cfee9763064d42f4a'), (18761, '8861f7b390589d36a36911c7edc527ccdc5cf99b5e40fe62c521c41129d14675')),
    'core/tcl/document_source_api_v1.tcl': ((17076, 'bb1e6c0289791914f964c423597088dad47e05be1ec609669a4e8962aadefd68'), (18010, '80359298c309a35350d6aac7d3a1e3ac3ca20f4dff24fb33566709ce22c7a051')),
    'core/tcl/viewer_gui_document_v1.tcl': ((44854, '1e6860972eb81fbaa48bd6115c7f77904824da2ab28e1123f5d779a19cfffa12'), (44855, 'd421825a88b4c7ce26446d1b71b820ed6a274ba897edf07771bc590b31ebb93b')),
    'plugins/modules/math.numeric/CHANGELOG.md': ((37442, '91aca4694701b974c48ab764db0a990eaaa9642de870e06978ac347b587bc4e8'), (37615, 'c02fceca66f0a691e159ab2629a240717186c2b32108036ddf632042755efa0c')),
    'plugins/modules/math.numeric/NUMERIC_API_v1.md': ((196479, 'd2a7a579461f3027704e9d6e6bb99b7c0ef49f835bc4be24ebdd5f4fb1de2583'), (198851, '80b1d52d4280ab48cab21181008990eeed66614d8ca5a53749347be5c0b7a86a')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '0e1a9494ca99594f1671a65f391b0c3f4ac252e13070cd88a64af052d9165345'), (14312, '94410683e892e0ae816b48a7f714ae9343277927000ed4b90dda50b6b2895452')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '0e1a9494ca99594f1671a65f391b0c3f4ac252e13070cd88a64af052d9165345'), (14312, '94410683e892e0ae816b48a7f714ae9343277927000ed4b90dda50b6b2895452')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_v1.m': ((151744, '1db82b2b3971f4ec88137cda7d9c734f4fa23c655d7f35d19b3fd328c3e9b82c'), (158610, '3b90280ba2ae45295b7e78dd323bd521b70cca213731959b08f9a6faf188ca15')),
    'plugins/modules/math.numeric/api/operations_v1.tsv': ((61019, '4d07b5d55ae45c52c9c6dc7c38ffca0bbdc1564b81322851e893e8b19043e157'), (61389, 'b4656aa7c093d2fc74e717c4699c9a8bad1704daa2b412f4164d92a6c5722807')),
    'plugins/modules/math.numeric/api/script_bridge_operative.py': ((9602, 'c25c6611da9035758724ab56ca0ac1f397927696fe73eff899569796b1289254'), (11425, 'cce590d72a671eedf0f03ef2aad6b1e0fb16fef099e11220f367d51e5055dbc4')),
    'plugins/modules/math.numeric/module.ini': ((16827, '3a4860ba0b45480193e8aa88a2ac3e9e2f2dd4765503405848e9407f8b0ec8ad'), (16847, '9eddcabd640915c3ff0a6a6c335c9cece70a937028ea254600a956f6cbe1e637')),
}
PRE_ARTICLE_INSERT_CATALOG = '8209735c01f65fab4d488c0a3c502feafb79489431dece7bfd6da83d6f99bf8e'
PRE_ARTICLE_INSERT_MANIFESTS = {
    'function.finite_sum_v1': '258d33d0e64ab53e893e788a59d12335268bdd76fbede8ef1a6a977447623093',
    'function.functional_series_v1': '0d99960ab43d5b9fc3a8ec21b93590e667052aaec0260dfb88702945604e167d',
    'function.koren_static_6bx7_v1': '87cbfde15fd0d5e62e264515e0125f264f4316c4b8dfc8b256a99ed6c81af020',
    'function.physical_surface_v1': '2011fe62d128f6700d241676cf0e21d14c8d3b98359dc694ae9f5dedb4bb6f68',
    'function.piecewise_real_v1': '7cbe2d1af8bdb2a857bfb4cb37060a75dd94918edf9a37f41d9f541a2a97fc57',
    'function.scalar_real_ast_v1': 'e5d07672bd0f1295c852b04cea3534b881591a2b32a29d49fbc9034e0afe3483',
    'polynomial.scaled_binary64_v1': '995a5c5bb6d0f58dc042d76bcc372b5fcafe8fe0f7f8ca493752932ea96260ae',
}
PRE_ARTICLE_INSERT_SELECTOR = (186745, 'a6c58d8bea06bb5eaf975afdaf75d453a5875c8933c5e4c29a3fdae3ba503972')
ARTICLE_INSERT_TRANSITIONS = {
    'core/tcl/dataset_scientific_read_gui_v1.script_bridge_policy.json': ((184722, '2c282bd7b8f16651dcc049f9d954f227718707737fbc0d1d833d390e2a89174a'), (222554, '2e68cce158ea8d3e8cfdc44b2da5dc976bf6968fa1775c6fc37ed88d9d94be83')),
    'core/tcl/dataset_scientific_read_gui_v1.tcl': ((36822, '3c201ce66a5d7f2a4e74b4ce2a514a9c65afbf7663e2a48cb8a922245fe622e6'), (37518, 'e6ce743945ec81a48a1350546c02a4d4e5e81ed8d4c44d5043e02800423f9a83')),
    'core/tcl/mathematical_function_viewer_v1.tcl': ((17211, 'f1e3457b90169870016cb549b32f5b30b71044521274a6f31e8195bc6d7d97b7'), (17702, '5c1f9ce543b920bc1298f9002f4b00b7b84be522af970f07dc321b5734f3a703')),
    'core/tcl/viewer_gui_tex_v1.script_bridge_policy.json': ((3395, '78d43833fddce9dcf939765e594e7abf5ddbc8db7206d3aa57cea9a9f77fd15e'), (7213, 'c5252c2c50c556e0b86879f5b2c021d2128747baba4e23ace622a0be7a42ba01')),
    'core/tcl/viewer_gui_tex_v1.tcl': ((37508, '4901d4d58a794f811a1bea7ca6d35b8e5be0804e27712177f25858d518fefd7c'), (38395, '9f8c46d412afbf16acc070fbb2a3e8ea9739f4c3c81e3f0dbbf8d7d52234a10e')),
}
PRE_FORMULA_SNIPPET_CATALOG = '27e9e719adaaa129ce16fb35924348eae7c2158f1d334ea4e6d2fcc5a9e81810'
PRE_FORMULA_SNIPPET_MANIFESTS = {
    'function.finite_sum_v1': '2faf2a20a61a847e9823e004a6ba39f0dd03d7fb084c6645df530392f84e8290',
    'function.functional_series_v1': '3fdfe5c93c31b152c6ad73dceb43dfd3bd3ae95489ea8aaa64ad582002b5d408',
    'function.koren_static_6bx7_v1': '1bdb4894b02284ab94fca0e6e421de6d67c68871f4f65c1e26c0728810892edf',
    'function.physical_surface_v1': '9c3a6483f2c8e6372caffe3d35c19256ec4bc3cc10d22ce1b44872d29cab120c',
    'function.piecewise_real_v1': 'e34edb1ae32f220137d6a1ce7921c913efa30ddeb42c9f60a4109d17cacea859',
    'function.scalar_real_ast_v1': 'c69c004fc9a82bb165e972d1d76355b3d31dcdd6b37aafbc596589fcfbed034a',
    'polynomial.scaled_binary64_v1': '53846b19c54d1f4b4a2205f43efacdb9f03deca8a1307cc35ae4142d64d8e3b5',
}
PRE_FORMULA_SNIPPET_SELECTOR = (189176, '519da4457c258ba5952f0f916d5d85136ae7dc196fb58a6b6e68979236465fbe')
FORMULA_SNIPPET_TRANSITIONS = {
    'core/tcl/dataset_export_provider_gui_v1.tcl': ((2663, 'bd7d16def18fd937d9138a4688f8bc6daee9f8b04af698e58c68c7777d21a999'), (2813, '0c0db0d033a5e515c88e9a352c056cabdc375cf762cfb6f3f2a24216eccf31e8')),
    'core/tcl/dataset_scientific_read_gui_v1.script_bridge_policy.json': ((222554, '2e68cce158ea8d3e8cfdc44b2da5dc976bf6968fa1775c6fc37ed88d9d94be83'), (263629, '4c523666390ec14e96ffabb3f90f273c07438adbf964787cf48527dae1b47d54')),
    'core/tcl/dataset_scientific_read_gui_v1.tcl': ((37518, 'e6ce743945ec81a48a1350546c02a4d4e5e81ed8d4c44d5043e02800423f9a83'), (39046, 'a28def75fe89a67d44ebea03cfe94aaa6840173a8cbd3baffeca890d63a742ca')),
    'core/tcl/mathematical_canvas_v1.tcl': ((33386, '0e6c27adc1bc54b2641c76c05b6ccc80ce52148aacdba578a2d8258e92d449f1'), (33533, '4b95baf5cfd04e14bef7f711c12fc09fb0de46d0940b48dff44a482519402744')),
    'core/tcl/mathematical_function_viewer_v1.tcl': ((17702, '5c1f9ce543b920bc1298f9002f4b00b7b84be522af970f07dc321b5734f3a703'), (18590, '7efaf2474313a07f0385961617ecc3530bf2bb19787399a8a5a326ea0727e9ee')),
}
PRE_FOURIER_PROVIDER_CATALOG = 'b76af105f8286a55ce2529ad4bebd8bf202baafc9c7b4ee29e4a5b8b0d9e11a6'
PRE_FOURIER_PROVIDER_MANIFESTS = {
    'function.finite_sum_v1': 'e6a2afeef4dbdf6f494a34cb3afd3a60f4c7622fbc45ea0506d341b0026985c7',
    'function.functional_series_v1': 'a9eb02f23d83197fab99883b444904cffa9606538fb5e393b33ab14058d26643',
    'function.koren_static_6bx7_v1': '08f37f21a8fd98dc613643c7ad7d9484f2d08511a622e551e7cf4cfaf4ee4e17',
    'function.physical_surface_v1': '23534f7dbae7e36f1edbca7419aac24b451f08113f1f3608f351e21bbaacf6c6',
    'function.piecewise_real_v1': 'f5e259d3bf361b52096b0c9149b978ee970f155eeda09b646c28da7ae6f3640c',
    'function.scalar_real_ast_v1': '5ecf884de501f1783a6c10de299ff6604e76c91176984743fa345cac343c4801',
    'polynomial.scaled_binary64_v1': '579f64e69d8cdf870e29632e291023780113dd0a1648fd572cd0077b73ad8def',
}
PRE_FOURIER_PROVIDER_SELECTOR = (192003, 'f85df5c4114bbcf02d2651d790784d4e4de4090357bb3e5e85524bb98e8fb156')
FOURIER_PROVIDER_TRANSITIONS = {
    'core/mathematics/function_logical_inspection_v1.py': ((7791, 'f0d892b7d84f069ed0740a9a744fcf8a7abee202f0c55d87e2b531d45a7f472b'), (8474, '4a3cae0be34a533842a3e1d0665cab03fb163817fd9954fb6091f4de9ba6e670')),
    'core/python/gxtxt_algebra_samples_v1.py': ((3855, '17be904558c75e3b986f7a6f981d5729955102a97108b982d2285d5e733e4fac'), (4275, 'a5f5c2a3eb61673e34d076c5c1e1d7d5a554d5800b59500988f78ef8a4703995')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((9031, '8cdaa5b8a7dc1e86ebcbf63ed620ccb7f9774183891140b4abac14ff46f5f153'), (9650, '112ccc12c985a929fda0289cbea77643d828f5c7146b9f4736e02d113152d090')),
    'core/python/gxtxt_function_execution_v1.py': ((29099, '9bcc178cecb46acadd862b9764e40428a63d2fbdfe7579ef0029a40cc065a98f'), (29319, '0b143701577cf26a00534a37323ded032f178169f05e214fcccb0243e7563d0f')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((10817, 'bbcdddb34a17be8008f46acda5ec08fca248a5871c792679ca63551ab6c09b22'), (11600, '67ee1bcdafe77d70ebb0d334b05550d1031611450864ab9f2ee7da69107e43b0')),
    'core/python/gxtxt_function_object_host_v1.py': ((32456, '11cc14f89749291a2ab522fd45741fad8999c416c9555d2834e79019c193cf11'), (33282, '6b2d0887a39bdea4a8f310ede0af6ebac746f0de8287c79cd28e1b8ab4407303')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((28979, '08433570a04996150eb8c582cefe436a5af59efbf9b41779183d72644e7824e6'), (29219, '56a1614bc1f932333f2632efbe3545f90d092bfbda84477f29e9d9b2477f4f72')),
    'core/python/gxtxt_script_bridge_server.py': ((66112, '8ea749cfa9204c689e5fcdb7d8b0303e02c48997ba8d3ed9bbca0609e1551480'), (66298, '874b5ee143a230f5b050266667103797fc91c49d1c0489bcde382476aca2b0a6')),
    'core/tcl/mathematical_canvas_v1.tcl': ((33533, '4b95baf5cfd04e14bef7f711c12fc09fb0de46d0940b48dff44a482519402744'), (33931, '922d3c2ecd30d3260c97d516f3c24be0116228df27ce1a324bbea22d50e257fd')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((36993, '6685d8f77d89c7ecb235f46cd2c503cd173b8ff0c8286cd68a89d566fa74578e'), (37010, '1bf15ebf3d2de3fe7fd59730bc6132907baaf87aaf42fe549c1cb6e7b582738f')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((131302, '8bf0f6f07c41dd8c8111fa6fdfdd5a6beafea91b635a9bcc7805998858cef952'), (154888, 'c897205ad3ea408571534e5209b30fed414448c8441603bb7477285b13ac60f0')),
    'core/tcl/mathematical_function_object_v1.tcl': ((25017, '039bfda1565c6211d779bfed6fcad2213e898324ffa7a6c94d7493ae1b672594'), (26913, '08f2185aebacebb591be89023288947ba3abf5d13e4a530175d1273586b7e3a6')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((467048, '510818e79c5f66afe71753aeee12b69173f65986b1785f842608a6601538d50e'), (506763, '4838b48dac428f0d07347a12a35469f36c74e47ac6a28a54352eca8400d406ed')),
    'core/tcl/mathematical_worker_v1.tcl': ((42064, '6c5495899a7e33ddd73676597f07346cd1dbb5f9b4ab14ba8cf39f9c54f83886'), (42249, '075b68563d8213d4178a3c4303ec9df6e69a193750a4fd28e73f9d7bf8e944f7')),
}
PRE_NATIVE_LEGEND_CATALOG = '4b8f40830a4185ef055fead516df9c694fb4ee85bef22f6242b76a964296a425'
PRE_NATIVE_LEGEND_MANIFESTS = {
    'function.finite_sum_v1': '30f423058a7452dc4dd3491b669d48cc45c81f91b55088ea4cd50c238b44a6b6',
    'function.fourier_partial_sum_v1': '79c383bdbcf9a60aff1e3e0d3e71725001ae191b6860ce429cb538432179c6d7',
    'function.functional_series_v1': '30facf45cc3c81845eb60462cdce1d7422d69f1ca60108a3e495020f5ebb7937',
    'function.koren_static_6bx7_v1': 'cbda7337f8336fee8bb91a52cf9c29374dd01bc54f5763f5e9d35b744fc2d3d2',
    'function.physical_surface_v1': '5751f8b1311d44f692d63ed54a42ef53da4e126ff9b2911e9f69b711937f3d5b',
    'function.piecewise_real_v1': '6f44fe12b1286767052fe869158ef874f16d18b08ea279dbbb2a61144ba3855c',
    'function.scalar_real_ast_v1': '53a7e6812b62c9e796d7b8ec1bd8482e24744dab4a5be7ad20b3e10cbd81649f',
    'polynomial.scaled_binary64_v1': '73bcfa89f37384786b7307c2e3cbe60d7f52474cae515e62aef09fb34fb16b78',
}
PRE_NATIVE_LEGEND_SELECTOR = (196935, '5afe0dee0614994429a0812defe56014cdc9098f0388d5a4056f46e7fd96844e')
NATIVE_LEGEND_TRANSITIONS = {
    'core/native2d/bin/gx2dtcl.so': ((1794984, 'b9c2f275c3818d5ca18b889b27f3302bca5aee574df7304e6bb1cb560ad63e91'), (1795608, 'cc0a33e165c9c8095cd12d1ce21a1583b4671ba4292d6a61e336961ffe077c34')),
}
PRE_LAPLACE_PULSE_CATALOG = 'a853a3da8129e7238a6b5c00853a7c561f2023c123b018e10416f28ab2f66535'
PRE_LAPLACE_PULSE_MANIFESTS = {
    'function.finite_sum_v1': '9c3d35cc771ff94f9b4e7c71242f173463b6adfb4a187c685319bbb0ef91ddf2',
    'function.fourier_partial_sum_v1': '66d63d3113c474e01a1eee586ae05da9bdd02045685c0d6ab921bce5b631d0d6',
    'function.functional_series_v1': '8e6ab54a65a2ed39d4bdae2de6f2949c826b79752786651380d453697459a551',
    'function.koren_static_6bx7_v1': 'ce3225639a5d2e5803b8733d2d6ff7b3abc97c26e8b6469b6844cbdd855087e1',
    'function.physical_surface_v1': '654ed5e32bd8b4c5ddf8077a93c255136dd93ec5b2fafdac3cd40355b92566bc',
    'function.piecewise_real_v1': '3b15f0b21a04e0e51c1ee95c64d45e71c529801045ca9899948f80ecc410f9f2',
    'function.scalar_real_ast_v1': 'd76afada3858ef506d8f072eb9425925600b921b6bcb44045a57409ded6f1526',
    'polynomial.scaled_binary64_v1': '6f1d5e92434ae40d3937ab5e3356bb006052a26ad1a5d07189dbe854f0451b12',
}
PRE_LAPLACE_PULSE_SELECTOR = (198603, '4d09e51de730d3d6c94172e687effd6aa796e8673383c5feaaa627e7dcc82b72')
LAPLACE_PULSE_TRANSITIONS = {
    'core/mathematics/function_logical_inspection_v1.py': ((8474, '4a3cae0be34a533842a3e1d0665cab03fb163817fd9954fb6091f4de9ba6e670'), (9022, '37e88a5fcf3c3ff3c3c9aacba6816baf5ffbe7a323a9f1e2b7cf5ec6c8ab10b6')),
    'core/python/gxtxt_function_execution_v1.py': ((29319, '0b143701577cf26a00534a37323ded032f178169f05e214fcccb0243e7563d0f'), (32639, '29907b01506d41a222e2d6fea70af0e2ab2773726df4b08f82d4ad3998aa48c5')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((11600, '67ee1bcdafe77d70ebb0d334b05550d1031611450864ab9f2ee7da69107e43b0'), (11827, '953269af81ee6a3ffb9cd82ea46685955b49212066fd6d79291cf0c1d7287fb8')),
    'core/python/gxtxt_function_object_host_v1.py': ((33282, '6b2d0887a39bdea4a8f310ede0af6ebac746f0de8287c79cd28e1b8ab4407303'), (33335, '9d145a745629e1a58dc1dfc436888d5422236fd769c5cf95c2ceee60268cc970')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((150671, '41401ef907b11c939fc5a206a287db5633b5ce3eb112d28c7f558a341f229ce3'), (151410, '1056b1e1816c1d026c076fbcc4de8c5c99e12734dfc440149b9a3b1731a80f22')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((29219, '56a1614bc1f932333f2632efbe3545f90d092bfbda84477f29e9d9b2477f4f72'), (30608, '18980096303b80771f4683daaad406c87278e5c27b2e3c79d2f2031ee4163414')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((38045, '41f3d2350f61d9b3d15cf5fa274c7ca26eff99154383f576340e9cb8965831ad'), (38105, '78b9943aa18279501a5bb1aae86585c0297ec9e85b543b2916886f1510ea8153')),
    'core/python/gxtxt_script_inspection.py': ((39654, '92844493a2ef9ca284dd8d72939a38c4b05b7aec9852b36e25004bf8b569e549'), (39970, '8d6ac0ef598356cd2dbe5dc129eb04a3f4533f051ef21812c6cf8e441a8353b8')),
    'core/tcl/mathematical_canvas_v1.tcl': ((33931, '922d3c2ecd30d3260c97d516f3c24be0116228df27ce1a324bbea22d50e257fd'), (34711, 'a92c829d77eeb18f2552d7d9b9523fdca3f18ffc5a5bf0b85cefba48a273e6f1')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((37010, '1bf15ebf3d2de3fe7fd59730bc6132907baaf87aaf42fe549c1cb6e7b582738f'), (37033, '44a1339cf14d3e51ce7d96974fd56e882d3c48d0cab9ea4ca26250f77d0c0e6f')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((154888, 'c897205ad3ea408571534e5209b30fed414448c8441603bb7477285b13ac60f0'), (178902, '4ca66f9d7e43d0323f65993a18eb0cf9d023b90e6ba60855382448ced13acd81')),
    'core/tcl/mathematical_function_object_v1.tcl': ((26913, '08f2185aebacebb591be89023288947ba3abf5d13e4a530175d1273586b7e3a6'), (27298, '00ec114844da6cc8c510ac8e06f09431fb8f6b8a19b9ec882e47298fc4c38330')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((506763, '4838b48dac428f0d07347a12a35469f36c74e47ac6a28a54352eca8400d406ed'), (547362, '60edbb013e325640174d431973a7f5a7ba5bb362933769e65aa4b2abc5762656')),
    'core/tcl/mathematical_worker_v1.tcl': ((42249, '075b68563d8213d4178a3c4303ec9df6e69a193750a4fd28e73f9d7bf8e944f7'), (42453, 'fef26f4c6454f3572fd4066c666c704f61e010d80cd9ba9c193a1e09462e4744')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((512762, '338b3af678bafd7a0bbc48be121ab25c137b9f117e6749da4c8264e2d8c79b78'), (514113, 'c3519849c81902e1df3e99b54be18467fff0774cfe495c0970462102bfe1d6f9')),
}
PRE_HISTORICAL_INSPECTION_CATALOG = 'b952a77f8ad49c96f44911af8073987df9d1f8cf48e41bccc3cdb28e710cf88d'
PRE_HISTORICAL_INSPECTION_MANIFESTS = {
    'function.finite_sum_v1': '5c336764d17c2a19287ce03852f73242959baa40e84bf33075adb65bc2d05a56',
    'function.fourier_partial_sum_v1': '6fb39b870621cc33a530e5c68409eadc6e41543d5d8abf958fa467d4f7a663f4',
    'function.functional_series_v1': '6817ac476d15b179663f3a8e49c34324ab3967d272307a2c3155589ade24ce0f',
    'function.koren_static_6bx7_v1': '76948973ba24165be409e7ca12672e47b0dc45bace9faf2aec0e5ad70d5e4b30',
    'function.laplace_rectangular_pulse_v1': '82ee69530ecfdb076251b57c3d424ec27722760f6e0347363ea99bc89443904f',
    'function.physical_surface_v1': 'a52d48d05b35eec7b2c328f273c251115729790e2523d7cda6e37b221091c7ba',
    'function.piecewise_real_v1': 'ba328986568f62ddfe0a67b21954d32492f971f28e1d2909f9daf6fdcc19b937',
    'function.scalar_real_ast_v1': '80774c8f8a55db37ad1d79a22ecab82a576745356b04670edd868c094693fe48',
    'polynomial.scaled_binary64_v1': '581e5e4620015d32474cdd7a325829a6160fd73f999c467719f6e51a43d73489',
}
PRE_HISTORICAL_INSPECTION_SELECTOR = (204228, '3376f53f66f2427766172ce8318c56aa12766bfd28c356990f41ac54fc45e806')
HISTORICAL_INSPECTION_TRANSITIONS = {
    'core/mathematics/function_logical_inspection_v1.py': ((9022, '37e88a5fcf3c3ff3c3c9aacba6816baf5ffbe7a323a9f1e2b7cf5ec6c8ab10b6'), (10924, '96d9983e352fb49f220878525c92e1545f0ff92092c94983ddbb6709af9f56b0')),
    'core/python/gxtxt_function_execution_v1.py': ((32639, '29907b01506d41a222e2d6fea70af0e2ab2773726df4b08f82d4ad3998aa48c5'), (32538, 'bc3e40931bf902f52f7098fdf44edff59f1bc5efce50ecc09d27c93fd8930bcd')),
    'core/python/gxtxt_function_object_host_v1.py': ((33335, '9d145a745629e1a58dc1dfc436888d5422236fd769c5cf95c2ceee60268cc970'), (33353, '22a78c1a6a90b76b511a6a501e1b1cccf0e1dc077589104da79a182f76aa72a5')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((30608, '18980096303b80771f4683daaad406c87278e5c27b2e3c79d2f2031ee4163414'), (30866, '954847cf02a7760dd4e3c9b10c3f08c3c5b051bf0f75d287b61a26e65f78c154')),
    'core/python/gxtxt_physical_surface_host_v1.py': ((21879, 'f52617fd61c135e745e318e1412fa7ff032547b58af465e4bcf6a64d2200efc2'), (22027, '65e5444c8fe570c30b9e66228a4a107a9d0bc7831ea3989079b8c6706406a650')),
    'core/tcl/mathematical_canvas_v1.tcl': ((34711, 'a92c829d77eeb18f2552d7d9b9523fdca3f18ffc5a5bf0b85cefba48a273e6f1'), (35450, '3643dd6f174b59dbe4de70f7b9919b09694514f91303d7938ca7499314b1406f')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((37033, '44a1339cf14d3e51ce7d96974fd56e882d3c48d0cab9ea4ca26250f77d0c0e6f'), (37059, 'bfa7c712e1af3e6cfeff052a45a4f1a602f6b91eca7dba1f9aa274ee41c710a8')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((547362, '60edbb013e325640174d431973a7f5a7ba5bb362933769e65aa4b2abc5762656'), (588845, '1ba57aac78ff5bbc9bf5906aea95ba7dc91c73f9432d6c5c963862c2a9e6bd6a')),
    'core/tcl/mathematical_worker_v1.tcl': ((42453, 'fef26f4c6454f3572fd4066c666c704f61e010d80cd9ba9c193a1e09462e4744'), (42662, '798361bd5d601ad4df82fbc8ec03f6471e5d0c12b845ab70b5769b1e4a7179bf')),
}
PRE_DECLARED_LEGENDRE_CATALOG = '9e24e3b61ada0c6b340963ebe858f523ff50f82fa999d9f4221fa72408c1d5c0'
PRE_DECLARED_LEGENDRE_MANIFESTS = {
    'function.finite_sum_v1': 'a66b5b4c5a176cd6ef10b8a62295ea957a5b020959627a06c2254bda6ae55036',
    'function.fourier_partial_sum_v1': '9b8a16070cf80eb3bbfffa6d24e52f4d6e3599afdaff457b64858597d5004801',
    'function.functional_series_v1': '1383bad0a5669936bf8959b738ca84cd2890f7a3a3db9d0c4ac1291096ea0220',
    'function.koren_static_6bx7_v1': '5842d755e24b785a2402c052f684fb07472e5f8a8160083fc4044e2abda16055',
    'function.laplace_rectangular_pulse_v1': '1351174fad255329c923bd7a236db774454fa310c96d11c57b16e0feba404df5',
    'function.physical_surface_v1': '85262bddaab8b7d8ec5aa1d59f9d816834745c86d19f155fd130ed81fcc9961c',
    'function.piecewise_real_v1': 'bf7eaf4d58ae83d705bb8e1ecea45b4a2a51508c14bb29cd28901c856a635f31',
    'function.scalar_real_ast_v1': '745b3b1949b2e41cd5b35da939350e27b9a129e43c2d9f9046e6534a2ebc2887',
    'polynomial.scaled_binary64_v1': 'a885a189f0f0bb686d9f777d56d6686b503b224f4f2c1083e6fac08fe1f7bb96',
}
PRE_DECLARED_LEGENDRE_SELECTOR = (208034, 'a259240b2b948c8dcd5ad8bd96f1d0dc7d5b2a7475dae038e9fcdf4f5129c549')
DECLARED_LEGENDRE_TRANSITIONS = {
    'core/tcl/mathematical_function_viewer_v1.tcl': ((18590, '7efaf2474313a07f0385961617ecc3530bf2bb19787399a8a5a326ea0727e9ee'), (18812, '409b20db04f7869455a3c85c325bc2f36cbaf04f3853ed336289f2a76211653b')),
    'plugins/modules/math.numeric/CHANGELOG.md': ((37615, 'c02fceca66f0a691e159ab2629a240717186c2b32108036ddf632042755efa0c'), (37914, '5c6b97ab96970bd387027b7629773d827d130db07507b44438b890bececf487f')),
    'plugins/modules/math.numeric/NUMERIC_API_v1.md': ((198851, '80b1d52d4280ab48cab21181008990eeed66614d8ca5a53749347be5c0b7a86a'), (199677, 'accbc9b1847cd552a513be3aa9d71211a1af9c2e12e90b0b2657efbb2d997039')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '94410683e892e0ae816b48a7f714ae9343277927000ed4b90dda50b6b2895452'), (14312, '374beaf95734fd5839290bd9a1174faf41556e9d675686974e0d09548d694193')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '94410683e892e0ae816b48a7f714ae9343277927000ed4b90dda50b6b2895452'), (14312, '374beaf95734fd5839290bd9a1174faf41556e9d675686974e0d09548d694193')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_model_call_v1.m': ((5733, 'c4af9db299700f14d484364097e9e58b3e9cf6dd62a7ebfcdcc32d01cbf2997c'), (9537, 'a0ea314135f87d276fce065db3891cc2ab01710ea565a55cd6dff6fcbcb04ae9')),
}
PRE_COMPACT_FUNCTION_HEADER_CATALOG = '1ab889b60e566d82f60d8887fea69a1d2885dd89f8cbad2a42a69169ac8082d1'
PRE_COMPACT_FUNCTION_HEADER_MANIFESTS = {
    'function.finite_sum_v1': '58ab47c1fbcefee43701428233979abbc4b20e37b6a1a419c1d42591e70e2f53',
    'function.fourier_partial_sum_v1': '03e34f562a78f1a5699e48f3fd7b4cc47e0c75586b68e1753374009a5352c412',
    'function.functional_series_v1': '22da07e4b507a076b2fd6416fa8137342f8e6ef5c9661885afbf35d48663354d',
    'function.koren_static_6bx7_v1': '30b9bcafbc5859aa9c4d55728d2c89d534e4f1849219097b138857f850f072ed',
    'function.laplace_rectangular_pulse_v1': 'c91d34c17c690226c4bf9e7227f84eea69e9ca5cb8a10c14ab98c405dc5c6dc1',
    'function.physical_surface_v1': '8b96872904a4882f8915de4c134a55200ce58b7e7976cc2ad36460e896dd7b5c',
    'function.piecewise_real_v1': 'd1e2d88b24d52019b390923fe5cf27dd1a62e17461708353ba34f1361916d882',
    'function.scalar_real_ast_v1': '0ac381e0ba328a65c61c46af5b4f7559477a804290d1a2cab065d7229386d519',
    'polynomial.scaled_binary64_v1': '9899ad12393dfbe7b48aa7ba2482299ba6b10451d9e5d302a1839b82b3e51028',
}
PRE_COMPACT_FUNCTION_HEADER_SELECTOR = (210933, 'd94b7ad636f0c5ce21acf7336933b2defb0428be4885fccafc0970f59cc5976e')
COMPACT_FUNCTION_HEADER_TRANSITIONS = {
    'core/tcl/mathematical_function_viewer_v1.tcl': ((18812, '409b20db04f7869455a3c85c325bc2f36cbaf04f3853ed336289f2a76211653b'), (19059, '58e46e7b9358aac00e5591a092be416f110d08b685b69ad039d3a3e46797313a')),
}
PRE_UML_DRAFT_STATUS_CATALOG = '2b81cd7da965a298337c0fd68e9254027c5df1e55b4b1a8e05a99bb8ab40d3ce'
PRE_UML_DRAFT_STATUS_MANIFESTS = {
    'function.finite_sum_v1': '95e90306490dd72edf04ba6e545c01463691a949ca658ff0dcc95c8920146223',
    'function.fourier_partial_sum_v1': '119dcc7d6fedec867f093da02603b4d7f621604ee10f1bfc574d220e4eeb97cd',
    'function.functional_series_v1': '176303bcf860bbece770953698a3b5580f71185f79148d5781bec571364da8f3',
    'function.koren_static_6bx7_v1': 'bf90decf7661392d16d4f8928896cae3a1d9e8cf12f87933debf741477ca1e9a',
    'function.laplace_rectangular_pulse_v1': '774adf448e01333ea2fd08efd745a044126bfce599947c1ff17c74da66666928',
    'function.physical_surface_v1': '5e12e8e271ecf6abe66c2992ff332e5752aaf676e829f2b286264334702514df',
    'function.piecewise_real_v1': 'b9f3afdc466e95c80998f0a1c9779513fc685213e3691f70dc77770618df51b5',
    'function.scalar_real_ast_v1': 'd69f628db3d2d0c9f1222e01f97cebc7f28a4354ace486e356eb7c85e56aa819',
    'polynomial.scaled_binary64_v1': '037cbd68523ea173ac78338a99125c98d85fd8ddc102671cd48401d6193eb426',
}
PRE_UML_DRAFT_STATUS_SELECTOR = (212846, '748c54e7471e2260ff8ace2ff76305a90e5eb0ce14a83eaf9917a4dc37d93ce1')
UML_DRAFT_STATUS_TRANSITIONS = {
    'core/tcl/viewer_gui_document_v1.script_bridge_policy.json': ((10879, '039a710b903f11e660d2cba8625fa9a88f0b6aeee8fb04bb7195b67a84ce224d'), (19273, '5c133d7d839ceede4dfe2a45e0dc3a1645987609bb337eb778a2e5d4728272f8')),
    'core/tcl/viewer_gui_document_v1.tcl': ((44855, 'd421825a88b4c7ce26446d1b71b820ed6a274ba897edf07771bc590b31ebb93b'), (45401, '62f46f3592556625d07a5f2b31f1a3dd6b172eb8d9efda8480304827ea1945e3')),
}
PRE_FORMAL_VARIATIONAL_CATALOG = '490a21d8513282350000b10f316aa6a18e75ba7ad0447e892d9103dfb027af27'
PRE_FORMAL_VARIATIONAL_MANIFESTS = {
    'function.finite_sum_v1': '9b16cad4447e65d861b9391b7774d1261055cfc19bd2e4a9859edb10e0ce6b49',
    'function.fourier_partial_sum_v1': '434fdbe0ebe6fef26a9d19842403ee61eea7f93a8cdb4b16d3ba7bca5e011a71',
    'function.functional_series_v1': '612d042a3576ded49c375b99208ad03874b030891f54d891a28b53044ba974a9',
    'function.koren_static_6bx7_v1': '36b950798df383c6628324c66e1f6ac34bebcbab16ffc21af0ec11002fe5b9b8',
    'function.laplace_rectangular_pulse_v1': '2662cf9c5f6eba2ccb7fbe7a12fef8c71a354f788bbfa637fb06ff475c450275',
    'function.physical_surface_v1': 'cc15750ebeb4e66d4f20f484e1894b77820cb15dbe620313e74b390a3d56c4ad',
    'function.piecewise_real_v1': '0e2430a13e986acb39b194605c3b5471f8551c4923f2aff2ed74c8e86fe50235',
    'function.scalar_real_ast_v1': 'b3395e2c6bb5f0b9fd529ab1106b91e3b172d201c996e0803a8c433178f6c31a',
    'polynomial.scaled_binary64_v1': '8edb0830e8e90c43997cf0732ac885fd90c8b78dd215cb444766716474fdd377',
}
PRE_FORMAL_VARIATIONAL_SELECTOR = (214887, '65a8327b84d670c6f3826f9c32d75c10b00a836de1f32efd80e0ebb97a62b5fe')
FORMAL_VARIATIONAL_TRANSITIONS = {
    'core/python/gxtxt_function_execution_v1.py': ((32538, 'bc3e40931bf902f52f7098fdf44edff59f1bc5efce50ecc09d27c93fd8930bcd'), (33599, '84b4d003935ee37b5b09f3bf135d549b455df3ac3cba8c406d815b577bd85497')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((38105, '78b9943aa18279501a5bb1aae86585c0297ec9e85b543b2916886f1510ea8153'), (38166, '47374e7527c9aebe48f1864e2231ffb2add257e657f3692ad23b730ffdd984e3')),
}
PRE_QUADRATIC_VIEWER_CATALOG = '5d45d5a2c68568da4d8d15af9bd96abfb4a5f2f0659a8a38ad095b39004f0dd4'
PRE_QUADRATIC_VIEWER_MANIFESTS = {
    'function.finite_sum_v1': 'b5d49b9d4e6024e1a50ebc9ac95998386eade32e75c89104108b90b655b429d0',
    'function.fourier_partial_sum_v1': '583f037a7a918e204c70f7c3b5a75d52f8b3a5bb9b629462e02045c171c93298',
    'function.functional_series_v1': 'e07dc39d65931612256c10e47491d5e83d8f76e9646836c0ea2cede7627539e5',
    'function.koren_static_6bx7_v1': 'e70c63c9e9fa520d3d4fb1ed38db98a532bfff8c5607a54882dc1e341194f69f',
    'function.laplace_rectangular_pulse_v1': '62f1f53df99ebb825472da829d59f59d6095daab96d3d2bad21178801758dee9',
    'function.physical_surface_v1': 'aeab75a70d182f62307d61e675845d129df7ae29cb457bb84b4dba6be10a9cb9',
    'function.piecewise_real_v1': '715f44bc3f5a36c1e0ac4e47f745b06392244456cd3fc6a010d01ec0cdd3741b',
    'function.scalar_real_ast_v1': '07900216c7105574d0d855b5135bbf4008db1b6ea97d65671c4a9eb8cd14ce21',
    'function.variational_quadratic_v1': 'a25cd26a60f589d2eaf4bc9e217a73c212818e241a0a8a7f2aa3b375c4db9f42',
    'polynomial.scaled_binary64_v1': '88c20a39e9e46a1761a1375b7e883daef10210b32b5f3a602a187caad8f5b6ef',
}
PRE_QUADRATIC_VIEWER_SELECTOR = (217159, '3dfc6e1b0972b55208f74d6aa24198477ee7d098398597b473c4cbeb7008046c')
QUADRATIC_VIEWER_TRANSITIONS = {
    'core/mathematics/ast_function_inspection_v1.py': ((12661, '232f9ea3c9335522916afbda3a145bd3a201ab132849169448a1a119e573bf83'), (14637, 'b8c3d7091c5d22236c52d332e88f24be16f24e2cad811838315458261bd2c17c')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((30866, '954847cf02a7760dd4e3c9b10c3f08c3c5b051bf0f75d287b61a26e65f78c154'), (30967, '8853caa1183814b4928be39b4ede0670735a2c26f53a59e63964f5cb090d0500')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((588845, '1ba57aac78ff5bbc9bf5906aea95ba7dc91c73f9432d6c5c963862c2a9e6bd6a'), (631212, 'e708b5e376b0ebe84fa33839f2ba9c13cb5526cd4d437b7ad92520443af746c1')),
    'core/tcl/mathematical_worker_v1.tcl': ((42662, '798361bd5d601ad4df82fbc8ec03f6471e5d0c12b845ab70b5769b1e4a7179bf'), (42855, 'e410247a0f75d429eaeeaec5b716eadaa9823e459eae66ca4811aba580a72fdc')),
}
PRE_F1_SOURCE_CLOSURE_CATALOG = '8485b0c8b09296a3adfb9693762036a3d91bb02c8522a34eacbd9d0f0f0e27df'
PRE_F1_SOURCE_CLOSURE_MANIFESTS = {
    'function.finite_sum_v1': '3b1ff1ad48bb32fbdd7da01457ac2f95454c7f2a9e72977da69b11f8049731a9',
    'function.fourier_partial_sum_v1': '72a095a6a84e90dede0c522b3f20dd9dc704a73493f45dd3e81a7db929afc00b',
    'function.functional_series_v1': 'f10622be593653e8179a610c736326bccb0c387d60387118e9fe6238f897fb93',
    'function.koren_static_6bx7_v1': '11bef27b1aeb4ee6b4b7dc5f34b8f2053b7960e1ff9fab23522ae53a095b7400',
    'function.laplace_rectangular_pulse_v1': 'c5520aa1547c6fa50c563bfa5d82be24113e98b2c810be238cef8a52fd226b8b',
    'function.physical_surface_v1': '78208f0aa53088a8f366c7fb7f505e7f29b7702096ea13cee76fe0fc22ab7e8c',
    'function.piecewise_real_v1': '28457a3ad3c5c69701235932da6a4351802f9f1f926f87b99e0b421e2690deb3',
    'function.scalar_real_ast_v1': '852a3a82585617f3099fb09fb8163802c8836d93b2f5eab9bdf51a99f1fca831',
    'function.variational_quadratic_v1': 'b696562c36d90246a3a3b0154ee912803cdf5b0a309531ebb1169a65fdfa2e01',
    'polynomial.scaled_binary64_v1': 'd180ee7180520c4e41eb01295a69003f58712d36735d433e9b574b5dbdbca86e',
}
PRE_F1_SOURCE_CLOSURE_SELECTOR = (220416, '22c68c1fd345dab16d5c6b338f6eef47f698241d352ed45d737ae6e694b0ba31')
F1_SOURCE_CLOSURE_TRANSITIONS = {
    'app/gui/documentation_module_window.tcl': ((51354, '1e26567f84edeb79d8c2508aa2f5f7ffdcdad985800154fa8b257dfe27a31655'), (51975, '77a7493b35a0a900eecfe77b8a340d3e3d2f52b86bd285b2203d3e007852ad75')),
    'core/tcl/markdown_navigation_v1.script_bridge_policy.json': ((5497, '3419ab352b4b941f902193ec8402f365b10f12ee06622cd8cf994585f270ead0'), (8392, '3b89d1ca0975d3fa105d65a97f5e4188e76fd9971a6981de5e097d3be28e58f1')),
    'core/tcl/markdown_navigation_v1.tcl': ((23308, '2c8405661093f6cedd9cd44d838d142e8be8a9732b6de652a71b949b52bd220d'), (23708, '5e795a9482ff42d6e46d7a2ba4b03fe7e50980b699baf2dcc9dabcfa7c13b53d')),
    'plugins/modules/viewer.mathematics_explorer/module.ini': ((22416, '81436892fdf220a663f47c2ea2de4a9f50f4241b07ce0ab1754bdae10ba42aef'), (22499, '4747041f34ba485db61bfca4a935d8fcc9bb176cf18bef7869b7bb5afec844ee')),
}
PRE_JOIN_RUN_PUBLICATION_CATALOG = '8e8b0f11fd2f333f8098200365ba90a9251c3f4ac75423665d70b92227f8d4eb'
PRE_JOIN_RUN_PUBLICATION_MANIFESTS = {
    'function.finite_sum_v1': '63cf495144b41c6c290b9acc31c5b45fe55e83ea3eb311acf52756445082385f',
    'function.fourier_partial_sum_v1': 'b278933a25c13f49d378fe1aeefb3748b5b204e2e7471a36424cc63715b1e79c',
    'function.functional_series_v1': 'd178ad00096cc5ae1246e7a384eda5777310dfa4a998c1ce92078c36ad7774ea',
    'function.koren_static_6bx7_v1': '219d3637291ae898ac9b40490c27339c2c8cd8cb36a1a0a0715fad5a17308ceb',
    'function.laplace_rectangular_pulse_v1': 'a1ab25842c2cc2139826789c5838be71831506dc9eb6e8671c03c508b711914e',
    'function.physical_surface_v1': '91c312aaf780a2f8a58f7af36c315ccd23acae44791ec43bb50e456473da823b',
    'function.piecewise_real_v1': 'e13673fa1e689de78d348d38a12335e5d74b2fe2c0517dd2c0640c134c24dacc',
    'function.scalar_real_ast_v1': '99256bb898e4fb89d48cb3652625db8f50a1ec68ad65f83152c3fedd4f8f0458',
    'function.variational_quadratic_v1': '4b95fd2f6597eb9b6308df851d68d4e5082d8a5c07172b691c1f5964e406eefd',
    'polynomial.scaled_binary64_v1': 'de42a655c567347a2e8fa49f06871db7a05eb058bcf77b8c7a8383409b68ea49',
}
PRE_JOIN_RUN_PUBLICATION_SELECTOR = (222997, '470a40c3a00a10d2726b6de7b20eecf24096c9328a1d9da4c68106d769033814')
JOIN_RUN_PUBLICATION_TRANSITIONS = {
    'core/tcl/dataset_publication_api_v1.tcl': ((14228, '3b114b8d673f93e3036b69d724e2f701ceddc5c480f124b6fa6803d4d59b8b45'), (17322, 'da71fe94b6600bbf669e0e3f19b8835329abd6895ea87482986f36b63197e8ef')),
    'core/tcl/module_api_v1.tcl': ((346181, '0c8793b3a00f170a0914fb4cee0030661d448c68aa854a75881d14e1422c104b'), (348148, '3714b9dd4ec03c0e29285bf39becc8a6297c72450396ce77d601b8ebd935e2d1')),
    'core/tcl/session_inspection_api_v1.tcl': ((33084, 'd81f80fe2789896e7b550a29d8655a956aadd8c1dd37522d97f854833f4384c0'), (34065, 'd88f3fc24d67e3d758f99529be81dc004379c9b408344f21762ebf8733d2e860')),
}
PRE_GROUPED_ROW_SELECTION_CATALOG = 'f9a31dd998a8e66ba5ead6674a4e33d7fc84f577eea4373f5ea2e6f0f28bb7d2'
PRE_GROUPED_ROW_SELECTION_MANIFESTS = {
    'function.finite_sum_v1': '3d7c560393be62c632c7abcd3b3d7ab059c1aca619e58d08742d30b8bba76e98',
    'function.fourier_partial_sum_v1': '8171fab457d35e9d25fff3f18d91da187e4498ad41c8fc71d2ad4a3a00855069',
    'function.functional_series_v1': '43e94d39b510f461f93421541938a92906f98a92713dfeda954f2ecf4bece06a',
    'function.koren_static_6bx7_v1': '8d4aca4b70388d8c84932d4515db9e531707f11b8eab06868b7b653c629f6b49',
    'function.laplace_rectangular_pulse_v1': 'af2f481351513084609fb50ac481d7999be15d246c8db7d6cc5e5d91b47c8be7',
    'function.physical_surface_v1': '345f20b9deb3b297869da1b7480b21b74b56d67020a3d8db3270365e828d54bc',
    'function.piecewise_real_v1': 'c7367603c7877bc3882580c7df09473199b20dfa3066be9af24d328629cf69df',
    'function.scalar_real_ast_v1': '975f16111d87892ebf21d6f3ab0c583478d0d3c46bb12683c75d535f511e6be6',
    'function.variational_quadratic_v1': '0ee63a4c93bbd63deb4e5863b22ce0e6d77e8a1d23fba514d5d127bcb9b171cd',
    'polynomial.scaled_binary64_v1': '489aac7c496211fdc3e80a032c0f224663209168c58fb107a117c3b2959a98a5',
}
PRE_GROUPED_ROW_SELECTION_SELECTOR = (225372, 'ee2471ad5db18a0c8874aa559e5e635506eccac81b6200df2c1ab85862a1b398')
GROUPED_ROW_SELECTION_TRANSITIONS = {
    'core/tcl/dataset_variable_schema_api_v2.tcl': ((61266, '2c3559dbb9c273f7e8da193d2a94c6be739cfbb8c721d56c4d10a9ede0ea5bf8'), (61617, '35457e006a52c4b39d2b01488a8fdfeb1e87129a4580b59dc9c220fa84880335')),
}
PRE_REPEATABLE_ROW_LIMITS_CATALOG = 'bbc00cbe2e72e3245da8c6a34f732eb7567a8bf3fa4c3543c7161a2e9a9f9a3f'
PRE_REPEATABLE_ROW_LIMITS_MANIFESTS = {
    'function.finite_sum_v1': '97f7539af8f38a4bd29f4c1c0b415143bd8ed0491ae0decf0ccc350c92332b6f',
    'function.fourier_partial_sum_v1': '64381470311c8f676f63f7fa5c92f6f6e2982072ceace577031d7b9be894bbea',
    'function.functional_series_v1': 'def41ca4052b2b6e07662ff9c8a63805256981d9b9c7c9e73dd4c4c7c3718efd',
    'function.koren_static_6bx7_v1': '58056be3bbc16c492ebfa5f94af8c7babad8c9083c3228930b5795ae31b95517',
    'function.laplace_rectangular_pulse_v1': 'ace90db9f2f80a822f2e0d431dc7e72da2b47aa9040c68528793c131c92642a6',
    'function.physical_surface_v1': 'aaf3d3165c99e6ab9488a761a1b7593982fe3b0e12668ab4b88913d5914eb26e',
    'function.piecewise_real_v1': '94910cdfe9e5e0683495137a5e819f6890c829f95bb3521b5ffd6b280f2e9bd7',
    'function.scalar_real_ast_v1': '9fa895a42e62b12742e65edb979ceadae5d07a86027ffaffac8fe032eac89f28',
    'function.variational_quadratic_v1': '701f0466324aefe57874fd924cda2d7c23d1cbd0802274bb4ab793cc990639c6',
    'polynomial.scaled_binary64_v1': '6971a6b68f351d3d4bc92dfb1450969eafb8a60bb07f4ae023dcb3d5d06a42ac',
}
PRE_REPEATABLE_ROW_LIMITS_SELECTOR = (227369, 'd381a3f47720317dc8586ac6a285b6db0d457c48cb85d40d838a10c966a3e4a1')
REPEATABLE_ROW_LIMITS_TRANSITIONS = {
    'app/run_page_redesign.tcl': ((12511, 'ac0c4e151bb862dd913dce9594d65e2e34b113dd711ca9073b6bf62630544619'), (12799, '20e69f1f7570b2a7fa22339ddc2fa275631bf7aeb3d0e7b7a068016184ab7e6e')),
    'core/tcl/module_api_v1.tcl': ((348148, '3714b9dd4ec03c0e29285bf39becc8a6297c72450396ce77d601b8ebd935e2d1'), (348268, '1fcd5e515dc4dcd3c23f59ed11dbaffe71a9a434261fbc4c3a247f2a011fd3e9')),
    'core/tcl/repeatable_config_api_v1.tcl': ((42507, 'ac9a6a085b279712f0388d14c7da862ff209315b6b94246c7f758e7a52f889ef'), (44184, '6dc751d86321cde825122fa024316ce3dbdbf1368073e640d27e75fbd44ae314')),
}
PRE_SPICE_SESSION_INPUTS_CATALOG = '941cf27721da93bf12bb7b2c2af286e483c22b17c30eba8d8353d3e2da58bfdb'
PRE_SPICE_SESSION_INPUTS_MANIFESTS = {
    'function.finite_sum_v1': 'cccc2a6287cab5c960048d1cad44796f8436843c48f1e15128818a4dc10b3fbc',
    'function.fourier_partial_sum_v1': '549785a98336a56c174fc2c436e7cb162e8dd9faa6698e100297abdd487f70da',
    'function.functional_series_v1': '8c203c8accabb22b621c40631e07a4bc472a16d9d6a8df8ffc3fe93a1da4ddb7',
    'function.koren_static_6bx7_v1': '7b781f16cbaf19d453338d61df6c873320e0a715ada5ecb6ac36dde9d48ebc1b',
    'function.laplace_rectangular_pulse_v1': '28c80b8257e823955474fe352cf0987772b97026ed168ed7b788f4f59dfde4e5',
    'function.physical_surface_v1': 'aff3d26a55bf31f7621b0b67fd35c445c16a40e0bf960ff84269f3711f65384d',
    'function.piecewise_real_v1': '2cf99c23addbede5a7b3df661c78462e933db918012f1e34720ec4a6613b9f1f',
    'function.scalar_real_ast_v1': '19f2386b4af929a1d9a0054690e65b783ca9e5ed8145494901118dae7291776b',
    'function.variational_quadratic_v1': 'ad8543ad718ed8bf5a8cc4991d6cbc74aef1ae43754c17223b9094ba49959dcb',
    'polynomial.scaled_binary64_v1': 'ae9c7920845e278f205682e2254d1ee2a19a6498edd1bb6d1181792ac13ebee6',
}
PRE_SPICE_SESSION_INPUTS_SELECTOR = (229741, 'b8c8df98369f4d95fa48a0d8d20592b7eaef1b06348f02ede4a5204874b49dfd')
SPICE_SESSION_INPUTS_TRANSITIONS = {
    'core/tcl/module_api_v1.tcl': ((348268, '1fcd5e515dc4dcd3c23f59ed11dbaffe71a9a434261fbc4c3a247f2a011fd3e9'), (350396, '02fbda4b6c1f36739531a4fd707a6149668be6815d47266290faa212b5b4f613')),
}
PRE_VIEWER_MANAGER_TITLE_WIDTH_CATALOG = '1c50a91de643344c21d01d326d01229f49f16164825755b3f35482ab63509f6f'
PRE_VIEWER_MANAGER_TITLE_WIDTH_MANIFESTS = {
    'function.finite_sum_v1': '8343025fbc260e993dfe6cb38d3be3f5346fc79f38a8f94388c017a877283252',
    'function.fourier_partial_sum_v1': '5314699609b109947636d612abf4844f644fc16be6bd93d10e4912f0acfe8da6',
    'function.functional_series_v1': 'c3c2f22ad3182a44a09ee96fad3509c3412d130a2b94140c5cce56b07a2268ee',
    'function.koren_static_6bx7_v1': '92a87525c4df7c605bfb4a7211d898a2a2bc8882d3a97de78b4df0757222ef21',
    'function.laplace_rectangular_pulse_v1': '692c27c6bca54ae82c83fa0415301f5ffe77b8e9dde0cce5b65f2caca44a4a02',
    'function.physical_surface_v1': 'db14086db1c3ee147cdafae309670df5a8178142ec749e6d6718fcb9cff1ce7d',
    'function.piecewise_real_v1': 'f8b8f688c6386a561706fd019147e86c073d532937212efc297f1b5e5729b45d',
    'function.scalar_real_ast_v1': '050de20da5846ff9f3df14c2fb640d791af69512ec15b8153279026016464315',
    'function.variational_quadratic_v1': '37b4bdbac8eb3f3661b74c2f86d5326146cd4b702d0e6fc3b57706e1bf87c57c',
    'polynomial.scaled_binary64_v1': '5bbcb62bde8485170cf5c6c5b441f58012635d844aaea21bd277104787e18ccd',
}
PRE_VIEWER_MANAGER_TITLE_WIDTH_SELECTOR = (231711, '25eb9a1c596769cb0224978d5a769a1e43a59ad6a432c68c71090f689d13d6f8')
VIEWER_MANAGER_TITLE_WIDTH_TRANSITIONS = {
    'app/gui/viewer_catalog.tcl': ((13143, '732705bd13a13110a54e0061a63d97817b715085829af1d5493b217a5ffd3d8f'), (13909, 'd994fb146fc6c22288cd9b3f6ca63201bea642b4c7dbe84b17c3e235644b9611')),
}
PRE_IR_WORKSPACE_FOCUS_CATALOG = '6817ce6915e8d346ce3fc25dfa24bbce91fe3bacacae343b2f59f622566b2954'
PRE_IR_WORKSPACE_FOCUS_MANIFESTS = {
    'function.finite_sum_v1': 'cee307aae8860c543a7494dfde165d647b3b92181d7e600bcd7191fa5aab4b54',
    'function.fourier_partial_sum_v1': 'a5a11f1b5305617ee00f18fa672fc829e1672169c5542acf5570be0a95748e3e',
    'function.functional_series_v1': '59ca532aaada2543e80896b0e8e7a9f7ea5f50739464d2ee202449f4cfc249b3',
    'function.koren_static_6bx7_v1': '9715c7f26260dbbbae379b0b7f8a2211508ff191d72aeaf5f61e831dfd2d5e12',
    'function.laplace_rectangular_pulse_v1': '9c11a4ff09ed0e2323637ddd549be926c0ed626e0af08ba1d487e9d552ffabf1',
    'function.physical_surface_v1': 'd057091d2343d9749b41d14cdc68457485281e63e5ea6b8b95e68006ac46055e',
    'function.piecewise_real_v1': '04cdbc0a2d39331a00757a53d71a396622ce1fa1b2372bc874f2c473ddbb27e7',
    'function.scalar_real_ast_v1': 'c960bace2521e1cf03a6e7c80cc95024e0721e941043ec9b7098b08dad7fbd31',
    'function.variational_quadratic_v1': 'dc9fb9889e3c73a22d19f38853f4d67a3dd9089a1c85f4a908d6ce8ee8145cdd',
    'polynomial.scaled_binary64_v1': 'afe219472e5a0a36774dd6908f20a7f3e8f0fdbdc1ae39bfe21d10020341a8b5',
}
PRE_IR_WORKSPACE_FOCUS_SELECTOR = (233751, '7655c5f4ee0175e6cc34a26374f8887c18b77372bb9b8da619e1bdd67751ac7c')
IR_WORKSPACE_FOCUS_TRANSITIONS = {
    'core/tcl/session_workspace_gui_host.tcl': ((35320, '3819e6625a617ffabe9beabe0bab750c58f598ba17b034eed750bf48032906b7'), (35521, '9cafb81f999a87e2aa5a7326caa12f22cd27c4b144d2431a3939d47670c84e14')),
    'core/tcl/viewer_development_api_v1.tcl': ((85962, '6c8a7a51874d1c33cf41e9670945bd1cb597a02ff7ca1788a4f340fc3bfe97b8'), (87761, '1ed53ea320b3f35391caa0ae70fd67c75edbb7a09ae520691910d2f4dfcf1053')),
}
PRE_FFT_TEMPORAL_CONFIGURATION_CATALOG = '4a0f21102e786c5b1a46c8eaa498dbb674c4f9f4fb5512239e0726c4f0581366'
PRE_FFT_TEMPORAL_CONFIGURATION_MANIFESTS = {
    'function.finite_sum_v1': '4a09e4dc59524feedac62ed5bf50c848852e92d559cc66e37514aad2f8bf7842',
    'function.fourier_partial_sum_v1': '2ff7f177979fa768958d185589e6603a58c02fd45cdecf0a9383b9bed4b2945c',
    'function.functional_series_v1': '8ffcfcc3497a8327f8c84d6a99bc11bd81887d9e30e56582659735d567d2ae27',
    'function.koren_static_6bx7_v1': '2643205e3b08fbe03914fac16269276b4a891ac552b172518644bea7b792b899',
    'function.laplace_rectangular_pulse_v1': '531004fa8901d9a6902b7cd988fb040e219a54aa7c311119b4383f44544a6c40',
    'function.physical_surface_v1': 'bbdc33656557a4dff528d564ea2bf3a2671136a67b64b48fed8770ff86151333',
    'function.piecewise_real_v1': '64cdb9cb8bb93088927db70f900aa99c5a1e5143bc75dac8f88913df4a689217',
    'function.scalar_real_ast_v1': 'd51d72c23952b128f89ce973cbbaad7c51938340f99b51096b6f5e0549f4089e',
    'function.variational_quadratic_v1': 'cfc1732464081cc1a56652b85088e64e8eb91ed343098062b3af2b8bb194dc03',
    'polynomial.scaled_binary64_v1': 'b5587ba18fc99c2711095ddd17aaf3e705d173d637c09ed453b2df36c6e27ac8',
}
PRE_FFT_TEMPORAL_CONFIGURATION_SELECTOR = (235910, '7fa93bdfb2862b44c781a04bc1ab65250bacfaa33a60db06392a9f4ddc2ccce2')
FFT_TEMPORAL_CONFIGURATION_TRANSITIONS = {
    'app/run_page_redesign.tcl': ((12799, '20e69f1f7570b2a7fa22339ddc2fa275631bf7aeb3d0e7b7a068016184ab7e6e'), (13296, '0f73d58f81f51f3b3ffc8831176fbed0992eb95753d235e77c99171ec2c83531')),
    'core/tcl/module_api_v1.tcl': ((350396, '02fbda4b6c1f36739531a4fd707a6149668be6815d47266290faa212b5b4f613'), (350685, '1d0e25a77be341babf3749e42279f90191440cf9f8a811900f6a36d8097d20f3')),
    'core/tcl/temporal_set_api_v1.tcl': ((50295, '31c5d3f1d0b979249fd9748ace63768172edd661c73a77888e91b9ff7a888da8'), (53426, '454626c7b753c592e3b8b9df0ddb0307c656e7c20227921c4463cf4a1a34f45e')),
}
PRE_SPICE_OPTIONAL_DATASET_CATALOG = 'b0a3b8f4276f303344264f24f4fb741e2a456c861cad852416efcc17562f8419'
PRE_SPICE_OPTIONAL_DATASET_MANIFESTS = {
    'function.finite_sum_v1': '56db4542b84ea65356388fdc40e22915eda603a8c67081bfd024d5372806b9db',
    'function.fourier_partial_sum_v1': '2de2742f3f697b63d1c4d23be4a33c531a9804534e6db383d7bbee96ebc7ec1d',
    'function.functional_series_v1': '73f70fd5c55175603b64ebaa29fc4c6fc2967d2e2747360f6263aa4e64c95762',
    'function.koren_static_6bx7_v1': '31fa49f4b4d510119a6730f7fda69dbe87b267f2fb6e68fae11d03a03a98c5ce',
    'function.laplace_rectangular_pulse_v1': '46499e983fc7e2bea074421fef77e0888d2eb5d2dd639d1f8d3bdc98d834f4ec',
    'function.physical_surface_v1': '2d24556b60bb3ffb313dc41ebcb0b55ac36b41121356b608b529cf12e4dd6321',
    'function.piecewise_real_v1': '4f16ce9100b0aac5166cc38809cba974a5d4ffbebb750f348e35a6887a86c19c',
    'function.scalar_real_ast_v1': '71dd8ff54a259e364ececa8c10795588e90264018ebbdeb70081226baa1479c8',
    'function.variational_quadratic_v1': '79fda88f5b9636a3ad285fbfc30ad8b592605025ac8d42677634d9f47f9fa0c3',
    'polynomial.scaled_binary64_v1': '291b11db6ee100cd5dd39278d3803586b1a79afffa61fd080d770fe288bc5aca',
}
PRE_SPICE_OPTIONAL_DATASET_SELECTOR = (238337, '3de06f02ac2650a814ddfaa28c29df81d5b441dacf92f7a8d78128966ba5b3fe')
SPICE_OPTIONAL_DATASET_TRANSITIONS = {
    'core/tcl/module_api_v1.tcl': ((350685, '1d0e25a77be341babf3749e42279f90191440cf9f8a811900f6a36d8097d20f3'), (351425, '431f4dc0fc188716c174c614d484266dbbb1826e4c7e20f7733ecf7a17208093')),
}
PRE_IR_RUNTIME_BINDINGS_CATALOG = '6ccf0538f0dd24846eb0465429303899c8797e5f9253e263007117b24c255300'
PRE_IR_RUNTIME_BINDINGS_MANIFESTS = {
    'function.finite_sum_v1': 'b48b82b5376365bf7a0344f623ef6e8629e5f7f627f35bebf9e102a0f4a76ca7',
    'function.fourier_partial_sum_v1': 'cd5fdc97a4ef2f6ba6679deb98e70c4ae5b3b2c76d3ac1a6a50b1613e3e58e28',
    'function.functional_series_v1': '5fd4fceb0e7d293350cb403ea203cda2811c68ac66d49c012279e4aa6ecf50c2',
    'function.koren_static_6bx7_v1': '2864c8a65da825a4ce70dde1074c1a445297d46a639b4f282937e385600f6b83',
    'function.laplace_rectangular_pulse_v1': '081dbe93a2251b2f734534f5196dab2b5ade795ee278a0a8d2ca51fc3e72138c',
    'function.physical_surface_v1': '3d5d41fc6cd9829ea534a853e4e34d16b5db86f4307bd987e8364fc734740f1a',
    'function.piecewise_real_v1': '7614db9215a716865261bed13a2c92c2e593ac9b9582666bf3d7065d1a044f47',
    'function.scalar_real_ast_v1': '56de8ccade8c692e3b142ad9945c8ddd6590544253c86c245d2c0bff78dd65b7',
    'function.variational_quadratic_v1': '4ba5eda8728232f92cee4addba152d7ae4e2a235a76cbc70aa1ecc3bc8a0e7de',
    'polynomial.scaled_binary64_v1': '0f6b2a3defc762ac660cb10327138de402e2081120640cbd01f591b88cd4f697',
}
PRE_IR_RUNTIME_BINDINGS_SELECTOR = (240331, '8287c3b2ec4ccab70503bdb6595f1d1deed4bf5c5f83e17fddbb566194361ec5')
IR_RUNTIME_BINDINGS_TRANSITIONS = {
    'app/run_page_redesign.tcl': ((13296, '0f73d58f81f51f3b3ffc8831176fbed0992eb95753d235e77c99171ec2c83531'), (13736, '3cd5a6693cc837b3bd63674300a4d2bd9118dee8b07ca23cf19345a5afad4f03')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': ((61617, '35457e006a52c4b39d2b01488a8fdfeb1e87129a4580b59dc9c220fa84880335'), (65931, '4ff4724068584eee0f10c1abcbe20a6196b0fc502d1a332ba4173f6967b008ed')),
    'core/tcl/module_api_v1.tcl': ((351425, '431f4dc0fc188716c174c614d484266dbbb1826e4c7e20f7733ecf7a17208093'), (351425, '0bdfaa71b18e4d83bb307d03b042ebedf4221c9141404a4c6710638dcde92ef0')),
    'core/tcl/single_analysis_module_api_v1.tcl': ((11950, '716275ede5835d1ee07b0b5587bd55ac23aa1612f196b04a25aedcf0a3d7e894'), (12737, '1edcbd5c49c022d42b819261d28984093255082f5cddb0f8ee7d27592a593f27')),
}
PRE_XAS_PUBLICATION_CATALOG = '9ab8e592059bc2b92dc1c62ad24dddb12294ac966754366894292cb3b306478f'
PRE_XAS_PUBLICATION_MANIFESTS = {
    'function.finite_sum_v1': 'e7046762c65e30c12ce4251ebc600c9c360ea8782dfe1042b3a1b870cc0a92c0',
    'function.fourier_partial_sum_v1': '1bbaa3252cc4d66217b65e79aad403dcf4db5613eeeb2cb83166c6a272dcee3d',
    'function.functional_series_v1': '16f69943302f62d0bab0f8a3bbab0990fe6c8b695aa880c92ddca8a607066826',
    'function.koren_static_6bx7_v1': 'b29116462c10e10ea610ff529ae1f35152e0e0cc834011b656fa845ee47c3595',
    'function.laplace_rectangular_pulse_v1': 'd25157bc948613a41cc2960c601df4ab3fede05f609f70a96df6cde026c85458',
    'function.physical_surface_v1': '27257211b42e6775e9ee89ccb1d5c1d82d3c55421f4683bf8d9836e6c9b24803',
    'function.piecewise_real_v1': '2847ed7dceceb9041e46e4658e7394a16ebaa90aa592ea93b6a74e0146282f00',
    'function.scalar_real_ast_v1': '69cc5dc228251ecaf6c36022e546a1007bf4d4ff5b6de01049c241d7a308c70c',
    'function.variational_quadratic_v1': '5ee131d3f09e6114c9d2a5c6bc9bf44440203b4bfc16ef7e4a08486693b8021f',
    'polynomial.scaled_binary64_v1': 'd4d43b369f350e478de1677a9a1879cc5dbfd1bfdc149f3a6514254ae5dd1817',
}
PRE_XAS_PUBLICATION_SELECTOR = (242891, '07691e914972d7da029023e5438aafeb77916717bdc27ef77e06da980b42d744')
XAS_PUBLICATION_TRANSITIONS = {
    'core/octave/io/gxtxt_publication_v2_finalize.m': ((413, 'ecb7cc15732271dc1301c7dd9fc5dc607f54775ebbb0cfe2e6f1ea60cf5c131b'), (512, '94d8e1c0bd8796142571f20dc8b6b9f962fb0740d06689fd4f68eda5d5d28e7c')),
    'core/python/gxtxt_hdf5_writer.py': ((14615, 'e429be474d50ebe086c62a84c747ab1a203022f2c98ef2208758f69e67ae63d6'), (14970, 'a6e0ab13d4d9298cc934c340e76c2b66f0dc87902e77e4364101269aa7c158ee')),
    'core/tcl/canonical_dataset_api_v2.tcl': ((71599, '7fbc1b134d0dc7759a29714e9354939fbc4fd0b394613c49964b29bbab8f76bb'), (71782, 'ca382f804b8b7c3c910f9cd8b3a0c94b9aafe53f5bec3abe7ff39368af038939')),
    'core/tcl/dataset_publication_api_v2.tcl': ((84979, 'c606466e15e95d23c273eca0b48b8d2d2f98755ea12de47c875d6dc32c755033'), (85374, '577c6390060f025da9d65afe6372719628964234ae4a8d61d052bb83446d65a2')),
    'core/tcl/dataset_publication_v2_bridge.tcl': ((7076, '26a6a37e0c2796d0d940ad97e96baa156ddf65c0599edeab64cdf543f7b7907e'), (11249, '0c7749f5418a5ff7587c271726c10c85988cd73ffbc65b81f8090134298ddc48')),
}
PRE_GRAPH_RERENDER_CATALOG = 'b4a32f773b471ff3a88984f96d848d6417fd4a1ddbafc317d4ff77fc1a6547b9'
PRE_GRAPH_RERENDER_MANIFESTS = {
    'function.finite_sum_v1': '430d4a5c22eb02d8f0bf1740a2aec9f5e51baeaa2cfb0fa82e42147f00c6a9be',
    'function.fourier_partial_sum_v1': 'de21599e8e00da88244df165e9b37c87c5c16077a40726e89b1b139411a56976',
    'function.functional_series_v1': '14b90b1b21333075e0818feee964f9931b63ee005eb017a2d86b07ded3624cd4',
    'function.koren_static_6bx7_v1': 'ace7d074ec18b4f106008107397ea99cf038f3ae802beee8879c843e99214205',
    'function.laplace_rectangular_pulse_v1': '66e0c52e7494482408c2faa6e54bb2d6164736e2957d82b844d70ecf306dfe91',
    'function.physical_surface_v1': '00074501a3254fc0a92b120dd4ca20b5acb9cdd82ee5b6ce0853b15c01781023',
    'function.piecewise_real_v1': '9bfa5f4bb24dd7799e7612dcdfd38c07b809a269246c3bbe1bf23b2d0967505d',
    'function.scalar_real_ast_v1': 'e3224b9ebc7fecf245dcfdfee85b9fd134dd9b4d3ca30487ff6e36b741ee7b39',
    'function.variational_quadratic_v1': '4f614a9b612f66e51ff3b6eae589695e1c16df60c4fc55278ebed11f8353fa69',
    'polynomial.scaled_binary64_v1': '20e41d604c50645b95327c99317938cf3bbcdfd02750bd2a56875efd5517c684',
}
PRE_GRAPH_RERENDER_SELECTOR = (245620, 'd1ba69599a8b7314e9644a6121055823a543807a59348586c871d5ccbfed5a65')
GRAPH_RERENDER_TRANSITIONS = {
    'app/plot_runtime.tcl': ((35273, 'ae47068850184d98909631deb60c2e625310214aaa0279f7d7a1d0e98ce698f2'), (37209, 'b1cf609ea7988527edfc185e54c778c00c15acaaf0a6db39577fbe1aa8e93bb1')),
    'app/run_page_redesign.tcl': ((13736, '3cd5a6693cc837b3bd63674300a4d2bd9118dee8b07ca23cf19345a5afad4f03'), (14159, 'a818011ddc7ec33b482b840826d29caf6eadf6e6fe7600d469288f25e9cdc7a6')),
    'core/tcl/module_api_v1.script_bridge_policy.json': ((4602, '4cab806a8e438b3975194c6ebd44ab6736310edf89c12dbcab1d24eba4480a5a'), (4602, 'b4ec92a6df2adf6f70351ca2ff5b51f82b7284385c51d0e23a97500e6c156d0f')),
    'core/tcl/module_api_v1.tcl': ((351425, '0bdfaa71b18e4d83bb307d03b042ebedf4221c9141404a4c6710638dcde92ef0'), (353229, 'c088572fdb5d337ba3ff6b4601f30bbc366e51e6a171848060f96e32dda3584a')),
    'core/tcl/parallel_execution_octave_service_v1.tcl': ((23721, '013ce415984e89bff7aa1c9282ffe1af25105616ac1845702818ee791b0f304c'), (23859, '4aa7d58d8e7bfca2ba03bab2191b8eb1521ad5e0722116ae2e2b44ebcc6fcb84')),
}
PRE_RATIONAL_POLE_SHAPE_CATALOG = '9a792924368bff775d047ab46742545b6bedbcda933abdddb4c7a82cc2c0142e'
PRE_RATIONAL_POLE_SHAPE_MANIFESTS = {
    'function.finite_sum_v1': 'ae20e732e714e0e1d9f6dee6f9a7a78393e45e0389c88ff87320b93b9b929d41',
    'function.fourier_partial_sum_v1': '5b4d9a906b6b678fa04ae125544007850d2e4679744626dcf9efcd05119a3c29',
    'function.functional_series_v1': '7a08e7d2dbebf55ecd52ef2c0a3aeb5be3a322413f99bae0e2acac96203d21a7',
    'function.koren_static_6bx7_v1': 'b0022d0d6b06ed65ba6dcb96682d5829d539520fc16a89363cdd9ebeaed38d53',
    'function.laplace_rectangular_pulse_v1': '98c55549783e84ba7f1e38efad14fb8abf41694c615bec25befb86fa29fea7b5',
    'function.physical_surface_v1': 'c7b52736c816aff1d37999a392f453158666aa315abbeed372a60917227e6c91',
    'function.piecewise_real_v1': '6e8632d494fa4930aa9383327c7892d6356be00b9ec37e8fe7975dca94a3065b',
    'function.scalar_real_ast_v1': '5ed89ef8f43fed4f09393a85c17ad7e8b1a1ce55c4564ade08bdd356fdf5ab8a',
    'function.variational_quadratic_v1': '6607324d27a3e033be58d37e86257949e0d3f6ca9381a486add5f9bf68d4e579',
    'polynomial.scaled_binary64_v1': '01680f238795f350f240ec831ccb6514b028f7cdb0ef6d327d2d4b1580af3dfe',
}
PRE_RATIONAL_POLE_SHAPE_SELECTOR = (248314, '0f348aec2d39a76ed1c3051a3e7d834338bafb8dd1b08827415c2dcde757e19c')
RATIONAL_POLE_SHAPE_TRANSITIONS = {
    'core/script_bindings/statistical_result_semantics.py': ((88973, 'ba2d1d8d39bad00b1ee91fb7629177bc4fbee95dc2551aef534bbf201475cd74'), (89645, '31491f0b2f8ecb6f113c1eae7fe1b2fd86b15a94e667cbfc746325f8bb1dc58e')),
}
PRE_WORKSPACE_PROVIDER_OPEN_CATALOG = '9d7167731c3785a5b259be1c1cc623a9c7939eefec83d1b5d4a353c508d16661'
PRE_WORKSPACE_PROVIDER_OPEN_MANIFESTS = {
    'function.finite_sum_v1': '44a8b4cc829fb2adb87b58917878e5442f424b7fe4358c77cdcbdbfb25677538',
    'function.fourier_partial_sum_v1': '3481d17e049b95f8f1e9f0b682f9db9144b342bfefd21316487e49c6a1d1dead',
    'function.functional_series_v1': '4e8be8e4ecc2e3a42231205d9568cb39a9fd9256708eeee3ac880ea5dc41f98e',
    'function.koren_static_6bx7_v1': 'fb9c8b393c3ca14057183394ed82f1ef0a9bc7249ad0ae1e5217026d47f6596e',
    'function.laplace_rectangular_pulse_v1': '3c0eda456f9069092651fc4e3167ced08eab07b17d17b9a8df5d4cda2536b80f',
    'function.physical_surface_v1': 'e108a3aa605fb26e9f90e05e84d5e77416d979a20230b1ae1c09fb76e760ae4a',
    'function.piecewise_real_v1': 'd426531f488475033cdaf3e589292b439b66a32740654719ff974c9c062f727d',
    'function.scalar_real_ast_v1': '72a7eda11d86281519571ba18c40fce1b20bc5981e7f48706e7c7499995328ff',
    'function.variational_quadratic_v1': '80796ab66c0d6808b0d4f798e105ca60fbcb468f1176b260a22201da4c85dc2c',
    'polynomial.scaled_binary64_v1': 'e946ecf4c8c857b44e9a76139c90615cd8a0aad31fbf7ea6dc76e3e5cbfafd0d',
}
PRE_WORKSPACE_PROVIDER_OPEN_SELECTOR = (250296, '60105f4762f056f250b1d10f375908344f45b1d50b6ec8214e2ee0e062ce4ecc')
WORKSPACE_PROVIDER_OPEN_TRANSITIONS = {
    'core/tcl/session_workspace_api_v1.tcl': ((55637, '111449c0f5acdbb30f28a623dac672931ae58a26478a6bcaa4d131dbabea51f5'), (55741, '3493e421c0c81cd55bd6ccbdb84cf1e8d064648903e77a27ca2a1f669e0372d6')),
}
PRE_REGISTERED_FIT_WRITER_CATALOG = '60fa98f48717eb4a1cdadbc1600866c8550530961a9922f0b2c7f8feb82013c8'
PRE_REGISTERED_FIT_WRITER_MANIFESTS = {
    'function.finite_sum_v1': '731e20248e70fe1488d4ece4cd8bda18aff608cd7bc8afb867dd40327136482d',
    'function.fourier_partial_sum_v1': 'a7e60a8afce0809c3b31d28956bde16762ff1b3b2aa479fb906b7db7c8afa834',
    'function.functional_series_v1': 'e4167697278a403f11485b9fd12d2a0453ce9614a862c3537a0e89f0b1b2acf8',
    'function.koren_static_6bx7_v1': '639297863627e14a043c7879b56ac87786433197175dd6e6b814b77293dc1e40',
    'function.laplace_rectangular_pulse_v1': 'a5a6a42132dbea4085a59892a2dfb59f2d7a6010a19c1ccd39b4f172932db6fe',
    'function.physical_surface_v1': '5af96cf55f2d739c3657afc6da556b5e510a41662ed2712abeabe3d999065360',
    'function.piecewise_real_v1': '0a6273f7927a031a57df4b9a10497c4819314467e11b1505e40f88bc597fbdf5',
    'function.scalar_real_ast_v1': '43f778801b21362f7a7e7ba81d05cc0b066cae50dc38849d5fb02d52fcae300e',
    'function.variational_quadratic_v1': 'b4fb0d7ebfa286f30ef85239f11389c23489f1be769628c1c5c77cc992a9d92f',
    'polynomial.scaled_binary64_v1': 'aa2650c8c4be19d34338e491be23bda0fe8b5228a3e4977c62780a3e90185d00',
}
PRE_REGISTERED_FIT_WRITER_SELECTOR = (252311, '40bd6d1dfff1debd3c0487f24ca0f4eed63807796844eafebe02bb46ecc91cf7')
REGISTERED_FIT_WRITER_TRANSITIONS = {
    'core/tcl/module_api_v1.tcl': ((353229, 'c088572fdb5d337ba3ff6b4601f30bbc366e51e6a171848060f96e32dda3584a'), (353398, 'f46ee69889b50a3f6e9cb1fcdffac971d97ea9c8ea19266d38c335d1754c997d')),
    'core/tcl/script_execution_api_v1.tcl': ((53960, 'aeb015e46ea431b15c892d1140a7b969d6f0053d2856274a0921204ed78bd185'), (55855, '4bda95bf6796ba57e4a7f6752d9fd0cb49a812e445ced77e828be422a980c57e')),
    'core/tcl/script_job_api_v1.tcl': ((115202, '8c1019ea5504e40a367e5da544577cf9521b353720ffc94d209e3872d6135bb7'), (116031, 'd0ff487196f5ba04aae4f7f0e2e320fca3e18ead44bc9c80503078e455de50b5')),
}
PRE_IMAGE_NAMED_HISTORY_CATALOG = 'c09028387bb3c2c4bc486da80b608748b637611f841f8a961029cbf243b81dbb'
PRE_IMAGE_NAMED_HISTORY_MANIFESTS = {
    'function.finite_sum_v1': '899137f20f2111ea1af22c6d3b3077583a3482d0b3d4eebeccc4678672eb5ff3',
    'function.fourier_partial_sum_v1': 'fd098c3cf87a5528307f8227f80f7c5e698bdb912f866ada397684da9a80b746',
    'function.functional_series_v1': '509b693302709f5ea0dcc1722aa18f79480034dc4f4fda64705034da971f4496',
    'function.koren_static_6bx7_v1': '4b57986234c7163a100cb70063fecc7ac8e0d3007ba654909059e02546302d71',
    'function.laplace_rectangular_pulse_v1': '08ce85d8f5fdc85d3409a2daa10fccb8de754867facd50658946e899df5537e0',
    'function.physical_surface_v1': '1121f553ca9356a678c28525b563f0fe1cc3a3f2a58054ad0fbfcdbfe1ba0472',
    'function.piecewise_real_v1': '8fd5aeec7a1b1d8cbb69f829ad9ea5eb41b9247f49db1c008368fce02d3dda39',
    'function.scalar_real_ast_v1': 'a97f737fee0ae992e38986950e836f584e175d71f33be93decea08d491b4ed64',
    'function.variational_quadratic_v1': 'bed71c8c2e7005195c6c1b16691fef5bfb8e69870aee8eb110407191e7fc3275',
    'polynomial.scaled_binary64_v1': 'f30d1243aa6fcb8529cca7dc2caa6ff5e57dddd4e4be3f3f8e4672dceb179ccd',
}
PRE_IMAGE_NAMED_HISTORY_SELECTOR = (254689, 'a06158ad586999869c42f81e3780343f0f0002003ed76d8208a6835ccda18908')
IMAGE_NAMED_HISTORY_TRANSITIONS = {
    'app/session_controller.tcl': ((12365, '63c51e384345f1ba0f042d693db857870ee299852294423af82c08a818f635a1'), (12809, 'cc6310edb59dcd10856cf2dc3686d918e47e6104f1e9de2107daab68cdae10d3')),
    'core/tcl/native_workspace_api_v1.tcl': ((37881, 'dba6fab97e284fadf8b374ee099526762c0dad531912bd8cb4aabf90385a4442'), (38441, '26dfa0e4acab4f400a86483b83b7f3a141f28aac607f89d453318b366b469d9d')),
    'core/tcl/workspace_history_archives_v1.tcl': ((20948, 'cfdaaedd89e8cca86041bdfac6fb8e2c3f3ed6a02e87f18a46629086e6c77afa'), (25462, '224ea63f9657aa8a83d1fe34147a9a5bfc5742cc7a8bf70680108555dfa73c9e')),
}
PRE_WORKSHEET_DRAFT_RECOVERY_CATALOG = '1f051513f58cab7b6dc53ad5217ea84ea5bcbabe6464c13604317bc11f53b998'
PRE_WORKSHEET_DRAFT_RECOVERY_MANIFESTS = {
    'function.finite_sum_v1': '1a3381a5ff8acfe41caee0878ec23cf8af06b0c205b0095ada3dc5269fe4d0d8',
    'function.fourier_partial_sum_v1': 'f1dbdd8acc7d2f1c9fb6ef71db009967ead0a764cbe284fe3131500cd90d6ff2',
    'function.functional_series_v1': 'c6ff80c895106195bbf171c32bff0089f00581893842531cefbaa02b45e6ac72',
    'function.koren_static_6bx7_v1': '9792c504d14851d51ec03202f6261e6571f31266b191b7aafeb71d85924565d2',
    'function.laplace_rectangular_pulse_v1': '72d0a58d1a1dacfa9c8bb65089746ab1cb094ecc76089e37fb6ca27b620bad49',
    'function.physical_surface_v1': 'a0e7e2caabd709aba79dceb3c44a5c5378be4cc56522885f8090bd4d66da74bd',
    'function.piecewise_real_v1': '132cb05d1ebfd39efdcc05120dafc44074c1ca288fcf742cb7773504c3a07b4c',
    'function.scalar_real_ast_v1': '06f528e7d2b4bbb96b056a70083485e4e20d8a9b19e69d6b2eb72d898edf5cfe',
    'function.variational_quadratic_v1': '5d56c1755d6328eaafaa4f37a3d72b7f76484d4afa775aec9682c4272872c3b1',
    'polynomial.scaled_binary64_v1': '32a95a14856b58b66b62d28a8231fc926d77de7ab39fba85bab2cb85c089e888',
}
PRE_WORKSHEET_DRAFT_RECOVERY_SELECTOR = (257051, '1f01ca4936cfea575d526e6a1455af1dadbe12a0f742dac7bf586c16b7d3f0e5')
WORKSHEET_DRAFT_RECOVERY_TRANSITIONS = {
    'core/history/libgxtxt_history.so': ((1403512, '3b36dabf829e7a2494bd250f1b6507bb874be5ac33487150599263cc7967c010'), (1516680, '00aa3b4413d557502e7d6314b9743380cea4a9af6a170ebc5d113225206dd8bb')),
    'core/tcl/scientific_history_native.tcl': ((34673, '6b24a04a36493fe29ad72d53cb92abb20f6b860775c792d28798bee9b4274a68'), (37025, '80a370df69bd8586fad182ef782432b0fe581037eb56bd95d9e2a613dd97e531')),
    'core/tcl/scientific_recipe_history.tcl': ((41151, '0b3a28d295c6a70659ef6b8cdd66297dad35d96efbcbd5cba40005a1362e399c'), (41464, '8e99cfdafaab4d7ee5bba7cb166a74153da7df86f1487c25bb1bf49bc3e3f697')),
}
PRE_SECTION_PROFILE_REFRESH_CATALOG = 'fa01d787fd232f36dd5596dad26b16071c703944cb5be63a9f9a7ad4af5372af'
PRE_SECTION_PROFILE_REFRESH_MANIFESTS = {
    'function.finite_sum_v1': '5f8f6778f78100d8e30ec33a116870138883e00e2aac328cb5067437c449ed4a',
    'function.fourier_partial_sum_v1': '6dff716383eb3cd1a9bf1e9143383a29d1fa5f532c8225be13383d31377c3dea',
    'function.functional_series_v1': 'd5bb254d3413e127a9fb7613ae7e5d988940e5a01b80c1b8b3693ce6005f95ac',
    'function.koren_static_6bx7_v1': '92372ed73e70edc10caeb110b19b55fde4fe40252ab0f2cbd3fc9c5d704f3b53',
    'function.laplace_rectangular_pulse_v1': 'e1f16753a2f2e0357ac97b7a90a466b21987fcb9884faa7dee6989d446d84fd1',
    'function.physical_surface_v1': '4b583f1f58281d26727ac1f9e16ec36d2f7ae649d4b4fc98b2468a9df9a60152',
    'function.piecewise_real_v1': '6a30f83dcc5b7ead800d009680969cdcb51cfcaed381b3d3c73ac7cd7ace4f27',
    'function.scalar_real_ast_v1': '1ec0c0c7b0cdf599540b1ae2f9215f57b552e9f69622cee9a8402709148676d8',
    'function.variational_quadratic_v1': '28cbdcf5b630ef1b77ec52effba8807608451f9a604e62e52a70faeda01f3e3c',
    'polynomial.scaled_binary64_v1': '08b33ab770ef01bdd73c82df9f566935aebb7f982f4cafa5a917e37378c91741',
}
PRE_SECTION_PROFILE_REFRESH_SELECTOR = (259481, '05c9232a0ea5b74ad8bb329b420b4b1ceb9501166a22bcf11f61f905d2df4c04')
SECTION_PROFILE_REFRESH_TRANSITIONS = {
    'core/tcl/dataset_publication_api_v2.tcl': ((85374, '577c6390060f025da9d65afe6372719628964234ae4a8d61d052bb83446d65a2'), (86284, '2881f6b6944a319a352974f1799f1c348155097581a3606b2ae3a8e8880f6ab0')),
    'core/tcl/session_inspection_api_v1.tcl': ((34065, 'd88f3fc24d67e3d758f99529be81dc004379c9b408344f21762ebf8733d2e860'), (34378, '53354c5b5a3f00d092ea2c9425478edecafe04920e72b985c7c2c030400cde82')),
}
PRE_CIRCUIT_SWEEP_IDENTITIES_CATALOG = 'cf61b482217b70833098848af8779c3b6ec99d1a0344be4b2e043c8576f19af5'
PRE_CIRCUIT_SWEEP_IDENTITIES_MANIFESTS = {
    'function.finite_sum_v1': '694a143948fdc6c91324cf86945aa7d16b685fab76a747e4e99ad45c485a713d',
    'function.fourier_partial_sum_v1': 'e4a54405395bbe1d6f24459789843fbf63af9616a6af66df6903f42beaa17300',
    'function.functional_series_v1': '8dfc05cbfbf2a9d1de6d39f2d556ca83e3ab135c757ac51e0fdb5e2383cb6ca5',
    'function.koren_static_6bx7_v1': 'f58c17a071ca568050a74b2fa44a00909ad27ac053b6ff5809eee70773d81bba',
    'function.laplace_rectangular_pulse_v1': '17c3a326bb4294d37a58d6e9ad91d3f86a938ab0db023fe54e746ddfe3da53ae',
    'function.physical_surface_v1': '5c40466687e7cc99d32fc41ee71b447f6e2f836d44218c975a5c7066b008f485',
    'function.piecewise_real_v1': '8eca57aa677e05d7c787ca61e75579ec390f419c99e48217f55c465d845c427a',
    'function.scalar_real_ast_v1': 'cc18a23071406d188c01cd41d0995122edf1ea05a3a07b1f5d42f5e38462595c',
    'function.variational_quadratic_v1': 'e3a5b543ffc6463a91fae93535c85bbcf523344c72330a32662645be8ee9d3d8',
    'polynomial.scaled_binary64_v1': 'dc7eacb4b904485bb8553e99b6083d7c9ea7116c9f74a6be630ef8f330d503c1',
}
PRE_CIRCUIT_SWEEP_IDENTITIES_SELECTOR = (261700, '04747cbb58420a8631119f8eb000fc8878773cedd163d3b4b55139c5d1c69e7b')
CIRCUIT_SWEEP_IDENTITIES_TRANSITIONS = {
    'core/tcl/viewer_gui_design_v1.tcl': ((207428, 'bfab85c0a0ad1d878b21fd5876c69b5b4b5cefd2f664837f9d4a9b124d51a5d5'), (209479, 'ee969eb184f5c7e6bd0211d63862d240795e75517b924c7e0bc78c2c5a69a6f5')),
    'core/tcl/viewer_workspace_sdk_v1.tcl': ((16152, '687fee80b86dfca90ea34cccc7d8450dd4dde9197c173d6e4daf3c19be9f1679'), (16451, '4847bb5822e7fc0605fc89f4741f7cf88e14664eeb0f4fb27639a0c175a469db')),
    'core/tcl/workspace_scientific_codecs_v1.tcl': ((40732, 'c0ca42167538809fe117bdfec6471df534163b6ac89cbdc756ba62cdeb120daf'), (41309, '4da6744187b35c469685bc7c32517d02f10a28e8dd18f8b415bdef55c611dec7')),
}
PRE_STUDIO_DATASET_BINDINGS_CATALOG = 'ef50700293bf694f0b6a529a9b0b6b5b7bf92c4ae2755ff4c4e71ce6266e9f1f'
PRE_STUDIO_DATASET_BINDINGS_MANIFESTS = {
    'function.finite_sum_v1': '8efce265afdc8d5efe641af0e207153a5f91ab2ce1f397f8c61cc7fffa84d4d4',
    'function.fourier_partial_sum_v1': '7455dc0e0a68eab78c528226331da2fc326e3aff49f6ddf73b80135ba15abe9b',
    'function.functional_series_v1': 'c7edebbd6331310048acad2d7834599b693182a5b32521488097db13fef97f1f',
    'function.koren_static_6bx7_v1': '940360eb7fb27411a0a64a0c44bb683a95e243629f030de101b2ba7f04f6cdd6',
    'function.laplace_rectangular_pulse_v1': '660d0bc028d8f2a9c8d6f656626fe93136d7e2a0fe8f16e6aafe37967e311d41',
    'function.physical_surface_v1': 'f549ead98c13d989cdf325307a035f5dc1940311add7a43bcedd79aee2e25e16',
    'function.piecewise_real_v1': 'be6edbffb2390cc8bc06d82308d7f90ff1255f9c66f512f2270f1f34a8f035ea',
    'function.scalar_real_ast_v1': 'f5945c954226e1d600f37873b308436f75668ee1e9de3ed5ebc43e20588f9f1b',
    'function.variational_quadratic_v1': 'c9442eb3d748caa594c8e7f3ac1ab61d7835cf72e60b49bdd95889942ba6083f',
    'polynomial.scaled_binary64_v1': '481b934966c79c07833a9226fa4af385bed521510a601288c0b5e1f5fd06c0e8',
}
PRE_STUDIO_DATASET_BINDINGS_SELECTOR = (264132, 'ea0e275333091457bc324c4c4e2e91712f10255455cd39f8c2853f703070e939')
STUDIO_DATASET_BINDINGS_TRANSITIONS = {
    'core/native3d/bin/libgx3de_viewer_tcl.so': ((530600, '54a2e9c3b4682540f671d428124324a4b42b8b50a9f402ae7445df3cc370f874'), (530784, 'df6fd1f387b20805875a63f9dc9794b7155b5816a72428edf743e7ea2c731e8b')),
    'core/native3d/gx3de_viewer_tcl.cpp': ((149485, '4db37fa912a8abd4ac4788b9f70d5652f4b842c2c32f3abe55bac68f3e049c27'), (150471, 'a4ce683194e2a4e2c9836403fdfca3bea57a056e1e8a687583e2eca35838f1e4')),
    'core/native3d/renderer_worker.tcl': ((6537, '023f1501b38dbc792d5b9eff4fe51362d4ca34e1cb72047e99872cb5e048c50e'), (6780, 'ab9aa4595fdb376b94c5a56e36cb79c5fc6d98426f50cf6e2437efbc8fcaae72')),
    'core/tcl/native3d_cad_surface_v1.script_bridge_policy.json': ((15290, 'c69c5f9c33fdd77a21de68f609da8665fd857123929e2dc3211220f98bc81a6e'), (15290, '1dd3b00913a638ec62ecb8baef4b22a9f5917ad8eda165d123b5133184d49af2')),
    'core/tcl/native3d_gui_host_v1.script_bridge_policy.json': ((38840, '61b17ac1b137446fe86715ed59f7c9c5d5b2ca919845dbc255c5ea6cbeea7054'), (38840, '504552bb615fc069001a64b6a4516883a381e58496af721b22c7ea3c1f05fc5b')),
    'core/tcl/native3d_gui_host_v1.tcl': ((170953, '83e7a44edeeff7d0048dec69bf1978d51b72a2a68734f36616e39dadd99a02ce'), (175653, '52c3318310a07c16970abe476cae0b322ba04ddca4301477821e5d24e7b8d092')),
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((165177, '6f62f4009a9b784937375015c09b603727d76cbedd2daf7333345c30488f5e52'), (165177, '664eeb58770a9aae501bb09afe342ff1c77a8e3bcb55edf939658693a491816f')),
}
PRE_NATIVE3D_FIELD_ADMISSION_CATALOG = '5c9ea69c1869642b136ad5735cbbddd6c0f4857eee3245e6818335139cac829f'
PRE_NATIVE3D_FIELD_ADMISSION_MANIFESTS = {
    'function.finite_sum_v1': '6d7b8649ab62e1e0c0e1865ea5a56ff05c8559f6e4880076c2b61bc55672e163',
    'function.fourier_partial_sum_v1': 'e81f35ba353d5b3e2e0831f3ad2c3825a2400f784f1f525acba2c25fa56f3ba2',
    'function.functional_series_v1': '44a900b855ff2e816bb466107cac7f1e8d82d312d35c7b39dee58527bd260538',
    'function.koren_static_6bx7_v1': '84d3d5acf5c91c2003201376c7e00da66e1025d1ec7b49fa069dbc75af8112b4',
    'function.laplace_rectangular_pulse_v1': '16a5382aad00c6e214b64a356a99c0e109dea67e3a7f50f42cd78e3c084de007',
    'function.physical_surface_v1': 'a4336c261633d48a9afd2fa7a87896fc4a456d6b157d028a221f880cf3a5aa77',
    'function.piecewise_real_v1': 'ef41c9ce97204353ecc50064f830f7fde04f432d8bb475379529905f1de00de2',
    'function.scalar_real_ast_v1': 'd079ef110b1cfcfe208c76df08751013ae47a4929b30d56d0c9a254d81e75005',
    'function.variational_quadratic_v1': '2c4cab1f68c84a5d71a8618d0dd1fe59e48c0e8df66eecc9c94acc9fefbb6a23',
    'polynomial.scaled_binary64_v1': '4a7546f004b914e499f2bddfc6cd5b88072b8ee2665b1040c8332518362817a8',
}
PRE_NATIVE3D_FIELD_ADMISSION_SELECTOR = (267436, '2a4d144cb3df177214a14b80e858c4a26328b5b93c1e29b794175ae1215a6974')
NATIVE3D_FIELD_ADMISSION_TRANSITIONS = {
    'core/tcl/native3d_cad_surface_v1.script_bridge_policy.json': ((15290, '1dd3b00913a638ec62ecb8baef4b22a9f5917ad8eda165d123b5133184d49af2'), (15290, 'd7fa2ea1372635fccde907a333e94424cc7d6cc288d684115c82c6e3b875d87d')),
    'core/tcl/native3d_gui_host_v1.script_bridge_policy.json': ((38840, '504552bb615fc069001a64b6a4516883a381e58496af721b22c7ea3c1f05fc5b'), (38840, '241405a23f49063558daa021bba80c9d4493fb6a9c6d1e49e78b1dfa0823685b')),
    'core/tcl/native3d_gui_host_v1.tcl': ((175653, '52c3318310a07c16970abe476cae0b322ba04ddca4301477821e5d24e7b8d092'), (179732, '07299d792255795f2aecc2a48086e71c907a66e279c6ef85fae8fb489d13ad53')),
}
PRE_WORKBENCH_SAVED_VIEW_LAYERS_CATALOG = 'c331daad0eebfed8e7738c9de6fe093f6ce676ff4d3c021a4b21455d7796b7bb'
PRE_WORKBENCH_SAVED_VIEW_LAYERS_MANIFESTS = {
    'function.finite_sum_v1': '820e72aeca03b316a600acc3a07b219441cdb7d614eb5a34465d2eba63a9e1cb',
    'function.fourier_partial_sum_v1': 'fe86ce3aefdde6559310048e9d23d0354e526e450dc89cade61d148990e0feb5',
    'function.functional_series_v1': '419ab4e4c6fd67d7e0f823b859034e72344ed11ee7bbe009eddafff5a87d877e',
    'function.koren_static_6bx7_v1': '421ea8c7fe2bb37d2cfbeaa4e9193a8a550d085c5e384a0ab149e3905f662faf',
    'function.laplace_rectangular_pulse_v1': '9d2becc06c5e2f33f96d99636142cf563bfb5057524754fd55059017d04e871e',
    'function.physical_surface_v1': 'e6bcf97d817f1a860b29d7f9efacca31eb3b1784cc60e2e9f83ace7a18634433',
    'function.piecewise_real_v1': 'd96c701b072cdf229134baf1c2e3c6cad91af0d80bb9d5f69ba29cc73491886d',
    'function.scalar_real_ast_v1': '5bffba746959f1d9cab734e86926964634957fe431b8560140c77b2f29bc57d0',
    'function.variational_quadratic_v1': 'c7435f57f0e997495083405b720daa18c9dd937bcca4c912137dc79bc37d9e2c',
    'polynomial.scaled_binary64_v1': 'd94d82d9ee7f65fa50183cc451724f628d29581ef85576a58ceef0c1a264b7ba',
}
PRE_WORKBENCH_SAVED_VIEW_LAYERS_SELECTOR = (269902, 'd84c9a3ff8c56cac2ec689d796d0dc65a9253431b0f0db394f7953bf922f4b66')
WORKBENCH_SAVED_VIEW_LAYERS_TRANSITIONS = {
    'core/tcl/native3d_gui_host_v1.script_bridge_policy.json': ((38840, '241405a23f49063558daa021bba80c9d4493fb6a9c6d1e49e78b1dfa0823685b'), (38840, 'd2f9cfe12ce8e30652b86f1fb1fd7a89033bb1dd4b62e485d8967079f4c23557')),
    'core/tcl/native3d_texture_v1.script_bridge_policy.json': ((9252, '46603c03a6a73f36cf0e49bf2b885d50a5737bbf7fae448a45191df98f7eb3b0'), (9252, '37571de87b2d730e37baaf661c15baa58529519d6a9ac6f37c5e3b543f227b17')),
    'core/tcl/viewer_provider_api_v1.script_bridge_policy.json': ((10508, 'b8b1542ea8bd93bf1a55ea5b5dc0d62bdb3330e0df5e7bbcdba87abfe7699fa1'), (10508, '92fde7c61d216108930cb601ecdc97646a8751a1e05806b56fed61add30ebaaf')),
    'core/tcl/viewer_provider_api_v1.tcl': ((54092, '3b2031d2690e6084619f2bd6d0f76a580c59895ac3a734d0660d77bad7d56e5c'), (56537, 'ef403c04acfca6b66291d5b233260655a96432c36ffa3b9d27d7fe58127fc72f')),
}
PRE_GENERIC_CSV_HEADERLESS_CATALOG = 'f50f83b960e91eded8c6d035efb793eaeeed8244c62d769a88bdecf3902c1a83'
PRE_GENERIC_CSV_HEADERLESS_MANIFESTS = {
    'function.finite_sum_v1': 'd204d61f0f7285cde1d39a34aa9af1f7c690317f93d181bc1e41020ac877ecd0',
    'function.fourier_partial_sum_v1': '2cde197b7d92524624ba574f75f67347626d25751671e212e6d64085e8d4a49b',
    'function.functional_series_v1': '40729bd2d7412d3b5beee08069c5fcbf2564df91d31de425948e4bf48048d057',
    'function.koren_static_6bx7_v1': '4b74f1d04eb8879bd1c64b4b487e77134f365db1f479ec829a5d6882f4c3b0c8',
    'function.laplace_rectangular_pulse_v1': 'da8d7116c708bdf6189897a3770c89f631d2ee67b93d35e76779de50c616b299',
    'function.physical_surface_v1': '7c5307e6273dad13962b2b473bc2b057bf045b2322805eb86e8ff8be563e13a8',
    'function.piecewise_real_v1': 'a493b2cb404e3f5688af0b1240622b768b67b4659b94f64cd3fee168c0ce6acc',
    'function.scalar_real_ast_v1': 'bf97a292f87b0afae5fc2a0d684668785a6fb9191ad8e633af09062636378585',
    'function.variational_quadratic_v1': '9be38f03febad6c8f0fcadda319b5a8bf5de4eeda20718be5bec09bbc1030bf4',
    'polynomial.scaled_binary64_v1': '014787de63d2bc666b1499ed80b980651ed09d6d3a2cad80bc455d4bfbab1b22',
}
PRE_GENERIC_CSV_HEADERLESS_SELECTOR = (272619, '238014205b8dcdaf04531f3b37cdb71e7b1e62aaed621b8e4bff17f614f31eaf')
GENERIC_CSV_HEADERLESS_TRANSITIONS = {
    'core/python/gxtxt_importer_builder_worker.py': ((16766, 'c64cb8e419adcb43e70f6d4fde1048e941c3fc3b94c3c3894c5c3f6d318c0493'), (16848, '35099903ee687a1c1ecdce14118abf01218eb1a1d8d12420c94918e75eae9baf')),
    'core/tcl/acquisition_handler_api_v1.tcl': ((161567, '2048f813e9a6056fcbffd4d1d3636e0c183eabb908b5efa113c19b0d9600552c'), (161861, '253c31c3926132c187d9355d87d3fb0758ffce8a963b3aa21d011abced231b5b')),
    'core/tcl/dataset_inspection_api_v1.tcl': ((49235, '848b3a8dcd466712d87b02ad73349260994d57eb5556bf28289fa44ed1c2ab4b'), (50017, 'cf526f800efba36c462c2c0bbcd1652e9021ce4e17c925e498171e73aac255ce')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': ((65931, '4ff4724068584eee0f10c1abcbe20a6196b0fc502d1a332ba4173f6967b008ed'), (66132, 'f3fe1703c90724c1096eb7ed95e9f56612f5b9fcdadcc9a250fa0b914cc45595')),
    'core/tcl/importer_builder_api_v1.tcl': ((27504, '47874bee3ab15632415d858821f5989d028935c320a996c62b0983e4747a6e25'), (27507, '11aaa12a713a377550984908a7ec35fc51ec6c5fddefd2a588f3007addeb8796')),
    'core/tcl/module_api_v1.tcl': ((353398, 'f46ee69889b50a3f6e9cb1fcdffac971d97ea9c8ea19266d38c335d1754c997d'), (355113, 'a96bc85455da623fe77bbc11c0da65cd4a19e91256aaadb28129a60f353098f7')),
}
PRE_PLOTS_BASE_CONTEXT_CATALOG = 'e0e077aefdd54005718e7136b7efbc4b1806e790035b01a26855881019fbdd79'
PRE_PLOTS_BASE_CONTEXT_MANIFESTS = {
    'function.finite_sum_v1': '5d1f27a2f5969f245f3d2a82ddf0b0fc0e997719f42c581dd3496c2fe4b88b8f',
    'function.fourier_partial_sum_v1': 'f137f816ef4da1230daacb8da033f8c89fe81250495badede1eb595a72d1769e',
    'function.functional_series_v1': '4f97de2263d0d216feb503af8fb91d45598283f16b5d6bb52cde9f9d8e0f1965',
    'function.koren_static_6bx7_v1': 'd4f5b09b7f6d0063271ca5d5a9ec918d9b772d8b6149635f43fe3921a4d0b323',
    'function.laplace_rectangular_pulse_v1': 'e4e4b36d272057a41363e57ae94914f159efb930b9b38755032594b95ae4435f',
    'function.physical_surface_v1': '9737696ea962205a4b3fb57cf7a046cf3f044755df54f63c0e4ef60cf76b7bcc',
    'function.piecewise_real_v1': '6415a2c32a9dd127ee11ddb174275148ac730d0510bbcda7ed47200902985745',
    'function.scalar_real_ast_v1': 'df476f8008b014399e3778314b309f1dd3d93e596bc8058286f331c474f0363a',
    'function.variational_quadratic_v1': '8abb9b67382c8cf46ffe3bad3d16daebb7bc46ace815302683e24fb5534fdd28',
    'polynomial.scaled_binary64_v1': '4dcd8cbcdc9233b31088d0b376818532d64dce994a4394e8a2abd79742b6b332',
}
PRE_PLOTS_BASE_CONTEXT_SELECTOR = (275635, 'c61ba8a5fb3ce739113f1dae7550e8e45ef6119a26dd0287df987819407363e0')
PLOTS_BASE_CONTEXT_TRANSITIONS = {
    'app/graph_browser.tcl': ((43675, 'd2b3a294ac7c934ea4401ea25dc04e7eca4328f7f86e0c96e7a35164c110dc61'), (43925, '1238ab3b941e200ab6d99aed436b4e57c0d6f71e958563d0c038fe1508a006f8')),
    'app/plot_settings_draft_gui.tcl': ((16871, '84940357e8af1469a103bef9da2f5ff9e5471f31712df173b27c4eaa75f449a3'), (17077, '3be1fed308abdde1a306f413a6db473d9bcdbc893c8e81d9d238d1061cbe0485')),
}
PRE_PORTABLE_GRAPH_EXPORT_CATALOG = '8f29d095151b4414ccc8ea60c03119f5a03674696f520eeef718c478188c551e'
PRE_PORTABLE_GRAPH_EXPORT_MANIFESTS = {
    'function.finite_sum_v1': 'add1a5d9a281e43660849147c02c0924606acc356108aa04eeb78f61541a94d3',
    'function.fourier_partial_sum_v1': 'c32bab7b3e197d0e3dc5f58edefd52f18d5e88c32cb29986cd05094cfbfa3af2',
    'function.functional_series_v1': 'eb8fd801062318141856f64d0cc347ae9d07ce28cd4279b4d835b7158a90f2db',
    'function.koren_static_6bx7_v1': '2aea1b47da2e11378061735791e6e3dc132c10d74e02ce367a72c6b1a1fcd440',
    'function.laplace_rectangular_pulse_v1': 'ecc7bb2ffb284bcd03a079fb53055a1a84a493425bad069784b6c0ba281298da',
    'function.physical_surface_v1': '46d1b646d71109699e25d46700bf38a7622807e8cd76e9f023df8a350b51dcbc',
    'function.piecewise_real_v1': 'db5eabdd42a97dc8fde7937132f2fd8209c4846ad6a6b59d919ce35740b9adc5',
    'function.scalar_real_ast_v1': '03881523a93f268a916c6ad6c0a603f13382d320283d8a2aea41de2e7aded5c5',
    'function.variational_quadratic_v1': '8a15c6ca89e048941554d8beeb2779af6cf98136c3d2f0c9115cff53501e6812',
    'polynomial.scaled_binary64_v1': '7a7ba73b09fdeed22b9b123e845f133e32bb5face9c72432ab66d458b9c401c1',
}
PRE_PORTABLE_GRAPH_EXPORT_SELECTOR = (277769, '734e87bba392c70d739c0798ad1917d2ce652d0bd6119ea67b2285b4ac048063')
PORTABLE_GRAPH_EXPORT_TRANSITIONS = {
    'core/python/portable_resource_v1.py': ((65938, 'e1f32a44ed168cfc796c99982f79e9111bb1088ef61d6d30c68266c5395f27e2'), (67432, '2a4780695035eb356321e6192f3641ad65d4d87b2337ba69ffeeeb9325b6363b')),
    'core/tcl/portable_resource_api_v1.tcl': ((54830, 'cf60470af3a9746a0dd4d1b4734d57670de1a2bfb18960d3e9a99d2b268737de'), (54757, '19971d220df460ddbc1b8fc1381c7c9200e6c7c54206560af18b8ed17f07b876')),
}
PRE_CANONICAL_GRID_VARIANT_CATALOG = '9303a9e33c8d17ea0012fa5c9dd277618b411f3667fff00b0273de27a28bc616'
PRE_CANONICAL_GRID_VARIANT_MANIFESTS = {
    'function.finite_sum_v1': '5668f2d44b827eed13b24e2c3832d961484a9d38cfd9c5bedcaa962bbb18afbb',
    'function.fourier_partial_sum_v1': '4b3bc6f340179defdf928b3dda33c98b226704935d89f58aed3fbe9fd5dbcec0',
    'function.functional_series_v1': '0e30449268a62740883120bd8b87e9cce403be5f02aae457dd33642c612d7972',
    'function.koren_static_6bx7_v1': '119a527ed91be2dc761ed21885e6509ac5e4490743ce7057e295eee035a4cfd3',
    'function.laplace_rectangular_pulse_v1': '62bad4c2087df23b2ba53c85b75d8964c357ca500219d22a9f1aae501925a339',
    'function.physical_surface_v1': 'def6178ae86559a09aa5ac42a15fc062d4dfc1bc215e24ec3b3e9b1dd57c058d',
    'function.piecewise_real_v1': '4442296222296c02549c409bdc0778066b6b6f5487c4d7fd42f6952ae7f1adb4',
    'function.scalar_real_ast_v1': '367f66a1969c3fdbd362e1a3bdd9e0443181ae0f40f902570a22080590b3123a',
    'function.variational_quadratic_v1': '380e9125cf7346681cc58369d1b6d2dfd679d139d58f4183fb81ce176c0ccd00',
    'polynomial.scaled_binary64_v1': '8a7343694d7f62ae86d1577257cae0da798c4799ecbe336e1262af25088a367c',
}
PRE_CANONICAL_GRID_VARIANT_SELECTOR = (279959, '8a9098b79119dad0e38568457a3954c7ff9c3ac93cc7b0d80fb553991a93b64d')
CANONICAL_GRID_VARIANT_TRANSITIONS = {
    'core/tcl/graph_renderer_dispatch_v1.tcl': ((15278, '23efd10aa5d6208c101821a7b9a029b960f9e3acbdf6a3a1d664cc0baf5f9d53'), (15437, 'bfda72f71fec21b673bac0b2611ee9c3c0bb2f2e01004e1806209605a3dc21fd')),
    'core/tcl/graph_renderer_worker.tcl': ((1489, '889134478e9e25c89bdf982517d3bea5e75a822b382d2deacdfd2dc5ff93612f'), (1633, '9afd1d6cd7fd1aa7cffd6878113647c92d6c21cd388e1dc24592a2433bc4f516')),
    'core/tcl/plot_module_variants.tcl': ((110242, 'd5cb4fc0976578d9da9b2154d263a301a1d0b8973ed9024dd6d78f4b83391533'), (111811, '1aa89afdab04a58bb5df5f69f258015d3db09ba8d75a5523288e0856e29ecdd9')),
}
PRE_PLOT_AXIS_GLYPH_CATALOG = '987fcae2543c6428a58ee6c74f4f0e5f669a5d27cca677c35c2bd0d16d6c9a5f'
PRE_PLOT_AXIS_GLYPH_MANIFESTS = {
    'function.finite_sum_v1': '898e03487202d7ea6c93b54ecd81352cd7135d0da1eca28fb99468cc7f47e109',
    'function.fourier_partial_sum_v1': '84ad81025fb57e875efff0de97b7673aa72f1046192a7bf9feb0e3c43cbb21a5',
    'function.functional_series_v1': '9c3d282fb6ae4f02daa90c3a00d42e93a9b647278d4cfac3ffc054ff64c45945',
    'function.koren_static_6bx7_v1': '92fcbaaedf082b8157934b9cd8f2630e779e4aaaf9c54b82d81ee965e8629069',
    'function.laplace_rectangular_pulse_v1': 'fd6c1d06a6febde477c3e2cf18d411f1105adf6320f3e79ef3085ef1a24e1494',
    'function.physical_surface_v1': '16c032e28d1d427c36cb34d5e3a194529c357124a16fdb016814ec82de8abb0d',
    'function.piecewise_real_v1': '47df4eb11c54213e6a980fc72a6b583286b6068d1aefd70736b09663b37596f9',
    'function.scalar_real_ast_v1': '08a4e70cd40a38aba8e8bee0dd21442fb465e03752fa309e10d348ae949df322',
    'function.variational_quadratic_v1': '119ce41f7b656186c57bcbc11a44cb43d7ac328efd5c690def5d8ae7207d27d3',
    'polynomial.scaled_binary64_v1': 'cffa5dc381ef427998b4b8ad6b50c034441d1676f418fbae131ff573333ad647',
}
PRE_PLOT_AXIS_GLYPH_SELECTOR = (282359, '3b25987fa929de30ac95f59e19a0429ec5bdd0d9e8558c8e6de487802e978c07')
PLOT_AXIS_GLYPH_TRANSITIONS = {
    'core/native2d/bin/gx2dtcl.so': ((1795608, 'cc0a33e165c9c8095cd12d1ce21a1583b4671ba4292d6a61e336961ffe077c34'), (1800608, '9f7f31844f3d892288f16207b32effb9b27c2260632efc1e5a7f2a0d834c6e33')),
}
PRE_FITTER_CLOSE_SAVE_CATALOG = '14de1667e612295ed1e0a6f9bdc594409ca2007a53e25281718d505c80ed531d'
PRE_FITTER_CLOSE_SAVE_MANIFESTS = {
    'function.finite_sum_v1': '19e74501c3306246d6c880860d5945ca57bb1e0767694b96919d47ec7fd30b1f',
    'function.fourier_partial_sum_v1': 'd55b300a5244ed8c061c1e0cef4c8065d53650d2b12a0fb017f4d56ced56879c',
    'function.functional_series_v1': '19448e0b66c6f439b96bc4c2944c8c9e43a21bc0eb17ce0a68a9776e35724f0d',
    'function.koren_static_6bx7_v1': 'a0dc0c135a69fd0a1592a7c27ceee15d5f04133cb30dd3d0925430f7415b1cd8',
    'function.laplace_rectangular_pulse_v1': 'ca7a44d94200f0697a1edc386999bd1f2c44f29b9408f48610eaf765175244e3',
    'function.physical_surface_v1': '26b55ba71563dd0c909bf44475491ed9a15b073fbd42f746e9b817655a7c53b9',
    'function.piecewise_real_v1': '2172be2d797e4dfe32dd4bc8a0b60c3572769c9d2b33601b3e119cf219b686f3',
    'function.scalar_real_ast_v1': '3a24d8fca6d85f2dc72a0316b7445cb3925aad24fd9fdfc748a6a72c4bd63790',
    'function.variational_quadratic_v1': 'b1b245a0dfec3ecb3f8821ea88261d622561c2f4a94fb60a949320cd1423cc37',
    'polynomial.scaled_binary64_v1': '1dead4381b089338f8436e03f73c1a26cb3fa37a36dcff24acae3960c443dda5',
}
PRE_FITTER_CLOSE_SAVE_SELECTOR = (284273, 'bfa018f0f0a6fc4738eba140776a0f3b6fcdda0cbbb09ad786eaa9c4240115d2')
FITTER_CLOSE_SAVE_TRANSITIONS = {
    'core/tcl/viewer_workspace_native_v1.tcl': ((25028, '3b0bec087a2ddcce886c9fe3725e085ee3804b336c5bad435f735a05dc6502e6'), (29869, 'd42889d5524fe4b840a8ef8855a2d36c3d828771175c5a156cac7fa5ad84b6f8')),
}
PRE_REGION_RASTER_DPI_CATALOG = '155cf013bf44dbc505376a2191b47974d5620b1a9352f938e35c554bec1bbf71'
PRE_REGION_RASTER_DPI_MANIFESTS = {
    'function.finite_sum_v1': 'e568f2611bf42250a89ea4d88d712b0e76908356b9867e69437b2bb0c20c9ce7',
    'function.fourier_partial_sum_v1': '5e95568c18eb39eb862af92c9854e14e18554cdeb4401f1eb80889862dd58eff',
    'function.functional_series_v1': '165e72b5fe89686ff41db446fa4df9aec70a23bbffa80191fc28b43ec10f1637',
    'function.koren_static_6bx7_v1': 'f10cecc4c9f9c25d9478c1abbbcef4b7fb7f1f01c7f411d8ac340686cd53d01e',
    'function.laplace_rectangular_pulse_v1': 'b9a8e95acbc6eaa7e9981bbc297ee5b868d4ed474f48d07872b502c91dbd91f9',
    'function.physical_surface_v1': '6bd8849d19989663f2d99d1f86616d64d62de6db026006df2b8e68b41e6a7e0c',
    'function.piecewise_real_v1': 'f3e2a6be37c2c7e4c021b1e514b115ffc2e5400213cad08095f191a420f24791',
    'function.scalar_real_ast_v1': 'c45d156f4b539158b363a0a1c6cd7174ac718c10c866ba09fa4fe5a1f4ebac1c',
    'function.variational_quadratic_v1': 'ca2b98f061c1a8b2b408046df35b89c8fa418c56c3720e8291f7899402199c3c',
    'polynomial.scaled_binary64_v1': 'ed56352e3caeb2dd14a71e4934bf684938e887aaa1f9d1371c8068f60e28f9b4',
}
PRE_REGION_RASTER_DPI_SELECTOR = (286218, '6ce85745678e9d2d4af642109a21720191d355ff3cd62efc4c0b7eb54a33d7d9')
REGION_RASTER_DPI_TRANSITIONS = {
    'core/octave/graphics/gxtxt_plot_config.m': ((8140, 'dced48d78676dab55ca3ea0f195005b7d86608281c2b75c1d47be999fd5f5136'), (8213, '848b4c6ffb0a165eb0c241cb03599910ee4b6086e3ee15b94bab6e559056a788')),
    'core/tcl/plot_module_variants.tcl': ((111811, '1aa89afdab04a58bb5df5f69f258015d3db09ba8d75a5523288e0856e29ecdd9'), (112050, '66b9c1a1539a18860085ab275fc7aba343654fb5106a4b37cc03f55e1a3db6d3')),
    'core/tcl/plot_region_selection_api_v1.tcl': ((26830, '3c23bb5cc5452770c43faba162f4c10da3e60e13d8fc9a9852e8cebd7e70c576'), (26914, 'f042d5676606fad7e2fc11b1b89cfef13ae2375b8ba451667578f85987e10cad')),
}
PRE_WELCH_VARIANT_GRAPHICS_CATALOG = 'aadb9e7e233a133564c27bf3c0806cdded500438cf903ef1e0214a185d56336c'
PRE_WELCH_VARIANT_GRAPHICS_MANIFESTS = {
    'function.finite_sum_v1': 'c07c89e69a487808b77066bfcb5140c140712ef1abb6b35ed51dacccc2712931',
    'function.fourier_partial_sum_v1': '1d819c99f19a029f4d96f4aa31b76c53ae2e2ef350dee11a625dba2018d09535',
    'function.functional_series_v1': '50af57abc8cc8cdc8995eb509e4b930376f2311bdb8671111e7c6430e43a0094',
    'function.koren_static_6bx7_v1': '8fd2a9e8e94137e3c65a6a6acdc161508aca78c5a9c4638e985acfcf989d8544',
    'function.laplace_rectangular_pulse_v1': '0ae0a02b663df0df34376afb777113dd60bc01a3f2bf93d18dd857e921c5ae93',
    'function.physical_surface_v1': '15594a2b1996514e36f5928e35369cb8b6cc4666c3a2b8d44cab60e1a021b1ff',
    'function.piecewise_real_v1': '6f8ed1337c95fb3617e00a10dd489152ad6b89bbaf484b909c028f8c5857aa9d',
    'function.scalar_real_ast_v1': 'f8f6ff0a0650f22d7a2a8f0902d76c025c7cbc496876fee411519305a7d06451',
    'function.variational_quadratic_v1': '9a8effffef843c0adb5f25dacdfa70bf2bbfb3df8e94b181e6c37e5b67c44451',
    'polynomial.scaled_binary64_v1': '4d784e067e91df3b95eae9574c5549dbcf4954586a50dfff8667b47e821857d8',
}
PRE_WELCH_VARIANT_GRAPHICS_SELECTOR = (288566, '49db20b474d439f0d63dd72bc4870511bd454d419b5d5c326cf6aca92f79cd0e')
WELCH_VARIANT_GRAPHICS_TRANSITIONS = {
    'core/octave/io/gxtxt_plot_dataset_v2.m': ((3889, '71d380d816855b186d98a8db45117fb66418bbdf97875a35ac1b07f56ae27dfd'), (4459, 'a0d236fb4c9a20016c0b1ab406e69e1541f0b0ff9501e8219ead9fd7dd7d3edb')),
    'core/tcl/plot_dataset_v2_bridge.tcl': ((7155, '185189d1dea52da8efd6d7d828068d52f8fb3ecd807364992b1ddf934cd1f070'), (10171, '8865b0aaccb87bc2b21de4d5a12470091e1383c93745bd253f398ca41f3c2360')),
}
PRE_PLOT_V3_FIRST_SCENE_CATALOG = '0e5b8056be86dd6e78f5a18d5ce3b7f266f9ee0e2518598e16396d663db48113'
PRE_PLOT_V3_FIRST_SCENE_MANIFESTS = {
    'function.finite_sum_v1': 'd4ff2d9b7be7e2d4e074d9a7bec7b8b0841c96582a45c3b0285b801589dcda74',
    'function.fourier_partial_sum_v1': '44227ae6525506e65c69e1c617af666d8f6441dd647be2481165addd82b5b4fb',
    'function.functional_series_v1': '7254f5fa43d8f1210a52907513513a325c683fb50580d6e59772db1dc13e33ab',
    'function.koren_static_6bx7_v1': '03b6dc7a6107ef5d46d3126ee9d33f81be4e41eb978476b2c3915bbe18a5dbfa',
    'function.laplace_rectangular_pulse_v1': '2cb769ec5a736639760a4ad589ef3212a2203752b4021de9a29353717bb664e0',
    'function.physical_surface_v1': '441172a88b50afc9c85036f88f7a262fc7b6f9fc0b4e6dad9e35de37d8474856',
    'function.piecewise_real_v1': 'b444cdb401bd3d439c7107eb11580c4e566b956b259306f5242695efdbe3486a',
    'function.scalar_real_ast_v1': 'a0ed5decd3b737d46ca59a5d1322a07a8ce51a34b63af1c296463712fca7e5bb',
    'function.variational_quadratic_v1': '9dee600d80d2b60f9b62ade84c61946a02deb54ba4ad6bdb1a9a97f003be7a8c',
    'polynomial.scaled_binary64_v1': 'fdbdc545081df85ad0495960581d9a3de48fdf3b696e1f2bd286371db26611bd',
}
PRE_PLOT_V3_FIRST_SCENE_SELECTOR = (290766, 'b6b685368dc5a70752be4f089263ff38f5f97eda17bc348c82c6b5a264406760')
PLOT_V3_FIRST_SCENE_TRANSITIONS = {
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((165177, '664eeb58770a9aae501bb09afe342ff1c77a8e3bcb55edf939658693a491816f'), (165177, 'bb19390a94e97d5d2b27e8959222985b8abcdc0dcde1a7b8aeb53b0072e032f4')),
}
PRE_DATASET_XYZ_PREVIEW_CATALOG = '9d2442a85f99b8e4429245676203a35a46f4332360fb4d88ebeaa90b0a18cf8f'
PRE_DATASET_XYZ_PREVIEW_MANIFESTS = {
    'function.finite_sum_v1': '990ad86b6d4ca0894177dde4c3b697fb59b8c8527b8c430995e5543fa381bdc6',
    'function.fourier_partial_sum_v1': '3c38aa37ec82aba77d5fb769ccb19e35a9273e7e64b254e71d175f6fbd66506d',
    'function.functional_series_v1': '40a629bbd0e8fc93596dc1703db6ced5823b34444647571b62d79abc5c84b917',
    'function.koren_static_6bx7_v1': '432c3c7b1a003e1657646ee507026f32c7741c3fc18ac5c8a790dd7eb0d64da2',
    'function.laplace_rectangular_pulse_v1': '063e1f97b7338740ec1cb59e2d9687bf7d84bd6f0bb059e9b95646b5a0868030',
    'function.physical_surface_v1': 'c523aebb5ec9c75177c297aa1d468a608316c62692eba0d747d4e51e44707f02',
    'function.piecewise_real_v1': '600ba461ac80822b16141b792b3dbf9cd8b8c35be4194b0ff3230919495d2354',
    'function.scalar_real_ast_v1': '24451641bea15967a3ff162f9e99c250016735e29713cfea34d6711a5f455a0b',
    'function.variational_quadratic_v1': '745e980d241f5b4f5391f345263ce0506c01492f53c47098f4a71178fedf5446',
    'polynomial.scaled_binary64_v1': '7902342dda377a173f9c5df28d286a25e449826ea85df567de5a6272ce131a4e',
}
PRE_DATASET_XYZ_PREVIEW_SELECTOR = (292781, '13707d92f63b7b97a4821c7c619104776141bf506fb466e258209bce8fa7585f')
DATASET_XYZ_PREVIEW_TRANSITIONS = {
    'core/tcl/dataset_viewer_api_v1.script_bridge_policy.json': ((17039, '9830a225ed838a939ec7cf4e04d2ffa6ac70ed15fc92b58fc2a43598a586ed2d'), (17039, '26fcd68f0eeee85498fbad1685bd3a8e5ac391112e98c0b105d99a41796402c3')),
    'core/tcl/dataset_viewer_api_v1.tcl': ((94105, '4f4a61ef97b31c0101b0feb06a3acc0ad044fb971c01473a062e8a00c53e8a44'), (94543, '114f0c8855ea703d2ae206a448d64a792ff8893e85296e63488ebc3889027d33')),
    'core/tcl/mesh_dataset_viewer_v1.tcl': ((26245, 'a7e6e24c3129e8e9ebcd88cc9a5ac7116f10b4821ceb42713b08bca09cb1d672'), (26237, '110a78369cc871f01de2a974757718ef60f4c49e8477c5f06663674716c71a81')),
    'core/tcl/native3d_compact_preview_v1.script_bridge_policy.json': ((7773, '78672c74ae903fa36ebfeeaa99b8a4a1778ba4e8af7fbccc7e36903b3a22534e'), (7773, '0499f1bb9d7c626286c47202468ebe8a943e3cf4d94515c0be34b34d8f8303d1')),
    'core/tcl/native3d_compact_preview_v1.tcl': ((34855, '285ac7fbaccadf84410fac35ad67cb41ac3224a924565c1256dee9279b699f20'), (36515, 'c8f16d8d92ed7062b5e54cba93868b0df4a37621a033212052da6109b3f93f22')),
}
PRE_MATH_COMMAND_MAP_CATALOG = '4c02a99d525f56ad995cb3671d02f5da1766f59e3f0454ce84ae30117787ae50'
PRE_MATH_COMMAND_MAP_MANIFESTS = {
    'function.finite_sum_v1': 'a5f1f8e0244bac2abee32374eba877cc7f458df2af9de6db83a4d625b48185d7',
    'function.fourier_partial_sum_v1': 'a0ce4c1073551ef6824626c9692b31afac430f9e696e100a1b982ea66d888e61',
    'function.functional_series_v1': 'd6ec30862b17223146f0a0fede7ae2c0dd3057db1bedf593b0875cc86f4d06e5',
    'function.koren_static_6bx7_v1': 'c72365fb8c0a075d3570be3270b5fc0d50e9a11b3824955b78a3f7600e83d160',
    'function.laplace_rectangular_pulse_v1': '431671496e33893a6c87fead3d4582d2b85c64a9246c566b3318dc0f21833260',
    'function.physical_surface_v1': 'ae805990826c1a27f45d017cc9c8270b4a1e184421eefa2549e174efdf4e9ab3',
    'function.piecewise_real_v1': '7d312f9338cabdc002c83a7fe59d1cae355452e4b321a22d404d9681bb792107',
    'function.scalar_real_ast_v1': '022fe94ece66a341016361392710b4e9f46c09d141cbc28ec6b42f5b69c38397',
    'function.variational_quadratic_v1': '34f6e7e4df090560a0cb793905bb75daefdb32a087b70ac07ab134dc63969675',
    'polynomial.scaled_binary64_v1': '8bd2141cbafdc4fa2b3c05189926d8665ac4c14318f768537fdf4739bd2915e3',
}
PRE_MATH_COMMAND_MAP_SELECTOR = (295592, '7272bf36b248ebd10ff9e83b0faa4f286ae2271e9d9759e19da67dd804603ea3')
MATH_COMMAND_MAP_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/module.ini': ((22499, '4747041f34ba485db61bfca4a935d8fcc9bb176cf18bef7869b7bb5afec844ee'), (22516, 'b018d2487551afd3e5d21513341003d0c4c6b9fe6e4565a876056d644a1177d3')),
}
PRE_ALGEBRA_MANAGED_NOTEBOOK_CATALOG = '690cfddc1ef29e03429b36abb47b0eb2cf1d2d47c09169caec4187376f3e6712'
PRE_ALGEBRA_MANAGED_NOTEBOOK_MANIFESTS = {
    'function.finite_sum_v1': '56fbf6c5f12047093599ff52966ef2143df9c60d81b3541dd6c8e713bb657586',
    'function.fourier_partial_sum_v1': 'e0fcbcbb0c1a8f5989c4dd9fca420f36e4595c8070db864a31011a2943b76733',
    'function.functional_series_v1': '032a433ef440f3c8e45cfb5bab96389a41b7a23eafedf40f79f46c9d3484a974',
    'function.koren_static_6bx7_v1': '1492d20c45ed4a02b301c1d4378dbf466d34e39edbbd99de266b63f20c96e453',
    'function.laplace_rectangular_pulse_v1': '255fae1cd5666d9d8ea0bbf16d0c6c4f7ac5b8bbf393fbee20e6fc7a2b7ade5a',
    'function.physical_surface_v1': 'ff77e73c9d05e036211ee84ef677bc58ed05b8e1a865253a3d436a7b49c1e2bf',
    'function.piecewise_real_v1': '27bf31182e7284d4053fc5418aa00c8215eeae0edc8c2f006c00caf820310a38',
    'function.scalar_real_ast_v1': '125af8fe2f5865730ae9d5a8340aa7bfaae53e0c80e65f9eb56fd479aaa5ee80',
    'function.variational_quadratic_v1': 'e2d73b269b622020044d7ec996a12f7896c24ecb049ba9905b115895615a6cad',
    'polynomial.scaled_binary64_v1': 'ed44d7181594f09937ca3a95fc4aef1d49f6fd38ba9f0216d3fafea17356f854',
}
PRE_ALGEBRA_MANAGED_NOTEBOOK_SELECTOR = (297540, 'd842547001a31618e1ee66af5d606a925395150fa745b3f049450b95af4ccad8')
ALGEBRA_MANAGED_NOTEBOOK_TRANSITIONS = {
    'core/tcl/curve_source_display_cache.script_bridge_policy.json': ((10455, 'abdce54c19b7cd518d4bfd94d80bba6affdaa9c46bfb7f5bee398f4868f4f6d1'), (12801, '07c788454613c2daa2c7d6d6c581759b9dd77dac6454dc52a241a42e434dfc92')),
    'core/tcl/file_publication_api_v1.script_bridge_policy.json': ((12473, '9459e9970f2452d57364bcba7f34c342f6a41a726fdec3eac0b90879490891c3'), (14817, 'cece6d1fa44c4fbb3f4ff801dc1741832184789b9de8d897c01b55fd1215feaa')),
    'core/tcl/interactive_document_resource_api_v1.script_bridge_policy.json': ((64640, '571d70977c0efa2143eb3fa02899149abb3556faee15a66b2e1824cbad9815c4'), (82308, 'e9f9c1b2fc412b7ccdc6990fb70fbbe89d498ef3a271ee87cd32149db383c7aa')),
    'core/tcl/interactive_document_resource_api_v1.tcl': ((42449, 'ee641ad5c0fd049c39b507fd5babe29b9e974783ffc4d696a9897b68304e203a'), (45767, '0774414e226b148a93158df79967a56e7d7f804af71b2e62e17a706e3a55b8f4')),
    'core/tcl/native_workspace_api_v1.script_bridge_policy.json': ((23116, '4f9f6507b75b89fbae29e1f09c3be8c4a0cacf66b889af604c5a3883da722f83'), (31858, 'bc0db64041dab9ad8dd346fbeb686ae31afcd50c32a71fa4b1997db12266301a')),
    'core/tcl/native_workspace_api_v1.tcl': ((38441, '26dfa0e4acab4f400a86483b83b7f3a141f28aac607f89d453318b366b469d9d'), (38961, '946d7188dbc4fb0721c8282f39b84c63310635bf403a13ad34e693d8522c16b3')),
    'core/tcl/session_workspace_api_v1.script_bridge_policy.json': ((12149, '5d5aee90374f8f1bbb8e6ae07bfe43deb28eb9969dc3bda33f745c0ece3d25a5'), (27028, 'cb011fb5cae3105e2d10219951f780f9dd5f401bcea5210f430df70c0610f728')),
    'core/tcl/session_workspace_api_v1.tcl': ((55741, '3493e421c0c81cd55bd6ccbdb84cf1e8d064648903e77a27ca2a1f669e0372d6'), (60945, 'ad0c577161072fe8d12d7c0ec4c6fadf04f9294ac3a2848f1cbb33a82565fb78')),
    'core/workspace/libgxtxt_workspace.so': ((9557224, 'b165192e0628849c3df1dc5bea188f5c1020a538035ca0c3d008d2cce86cfefa'), (10463600, 'ab9ebc7478f9116bcf997efaa5222d5f83b090f66c044448e65f074521856e35')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_notebook_tk.tcl': ((15892, '5ca2ebac51f42cd5ab05329e167f7f970c44e7adfc26c13191d91f34fd592b34'), (16273, 'ae7174a84e282b80da6b50149082934b9a02a2ffa5d8b7df4086028540474c59')),
}
PRE_ALGEBRA_STEP_VIEWS_CATALOG = 'c3c9d1ea10eec646a96cfa2efade8417d780febee24846bd0fdff28919021d0d'
PRE_ALGEBRA_STEP_VIEWS_MANIFESTS = {
    'function.finite_sum_v1': 'f9fd32f81198b3215bfcf0ce2b20c2296abaaaf90ff8753dc8a77088e9c93b53',
    'function.fourier_partial_sum_v1': '93c394032b2796fbf5cb1567c873a1b2c7ea8f015f7d95ab69541ee190090d2b',
    'function.functional_series_v1': 'f8c4db61b06986c34046087696f0373ebf680c8dfce52217c7b3e33e8dea6787',
    'function.koren_static_6bx7_v1': '3e04995ac80945f0c29dc04f0a656e65ce52fdfb591c93c21b8712bd5d5cc3dd',
    'function.laplace_rectangular_pulse_v1': '3d2d36c0bf57bfde66e5494222b56a29f993e7eb6e69e14291fd4488697505db',
    'function.physical_surface_v1': '51d672a5cedaec1a018113b4a43dc4d4c50ca12a93699e86d0ac76394a9eb3ad',
    'function.piecewise_real_v1': '28f3fd215435cc467576be3734a5da90e38b75925df2944878e86cd09d7a87fa',
    'function.scalar_real_ast_v1': '096fbd61db1d4a03dbd7922bfede1a81e82ced2202d167ea27081d0139fde6b5',
    'function.variational_quadratic_v1': 'ab786819348d72743271ba7277419f2367c345e08d110d29bb34728833504dee',
    'polynomial.scaled_binary64_v1': 'fe97444b4406d361028b945336ee56301f8ef1b4932a57ea1e5114e813a619bf',
}
PRE_ALGEBRA_STEP_VIEWS_SELECTOR = (302739, '2ff771c3f0868db456992424345fab0b521c6c2156ce141618384f8d56196ee6')
ALGEBRA_STEP_VIEWS_TRANSITIONS = {
    'core/tcl/mathematical_canvas_v1.tcl': ((35450, '3643dd6f174b59dbe4de70f7b9919b09694514f91303d7938ca7499314b1406f'), (39753, 'b452cb477c86e7b65c81cfdd6a3e487128bafaacc89c3a5e42dc84042964345b')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.script_bridge_policy.json': ((55073, 'cf8ce96bd7a03e0a4ab3d4c9a87724664eec2e7f63f54832f7619e560e38601a'), (73013, '288a5ced87914319c4bf3f92174fa3fed0dd179c9466777b707cd4c07b4538be')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.tcl': ((13327, 'fdbdb6712fbf8a0dfd61f2a6bf74ecdf16a60c7c7290f14aefce47f3a138195f'), (13752, '1ac8f0df3f2f142674ab3163150b6d03b08f51aa783dfc51be1802a721b686b8')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_notebook_resources.tcl': ((24732, '2406fc26e23280850ebe71b79bc7207b678c68fe7911847f1b75c78879bf4d49'), (25139, 'af48b350a619c303ef81950dba1299800eff6c4644cceb9bbdca1f5a305a6229')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_notebook_tk.tcl': ((16273, 'ae7174a84e282b80da6b50149082934b9a02a2ffa5d8b7df4086028540474c59'), (19045, '26efd208d237886862e497ab8a2ac4697f793e232757782e2b67e62a52ae05a7')),
}
PRE_ALGEBRA_SCHEMA_REFERENCES_CATALOG = '98aaa5cd168fbe88934f80576bb44eda41fac1297925ed6660e1808f53097a09'
PRE_ALGEBRA_SCHEMA_REFERENCES_MANIFESTS = {
    'function.finite_sum_v1': 'd606ccce9dd325a78e87c58210285493ddcddec190f814ddb9c2bde497ec3eef',
    'function.fourier_partial_sum_v1': '8e4cfbe7c6ed544488d52596ac10afd394dc5732692f65ba31d78922e752e7c7',
    'function.functional_series_v1': '3285a9cc9b3569a903a2937a3ae2d42abdbf47fbc43298e145510af769838ffb',
    'function.koren_static_6bx7_v1': 'd2dc0dce16dd30a33ed6bcf1b3d742d1c7d9eae23bd752b92c0b41a24fe420e0',
    'function.laplace_rectangular_pulse_v1': 'b11885dda7b127cc3d309979562ec8b01800927fff86c08dbdfae8c4ca0e6234',
    'function.physical_surface_v1': '1db02575c03528f18664bf59b1c4c842c6fbccdff5d80b9bcb28aeb8946d2a96',
    'function.piecewise_real_v1': '0e4170aaa1e1efcca09e6431c44cf8630b6fecdb2cf194509eecfc2e241418c2',
    'function.scalar_real_ast_v1': 'd6e93ae335fa974704c73bc5c32c0dd64871ef6f08d296a364232207ae320c93',
    'function.variational_quadratic_v1': '274123a49f0ddd4e62f46c2b97f2c642cc596cea223e37ac5f3744d4b7ba1451',
    'polynomial.scaled_binary64_v1': '175a35358b4349886d5cc8c296653e88d7913094d7bb8dcf28c9e26447b8936b',
}
PRE_ALGEBRA_SCHEMA_REFERENCES_SELECTOR = (305752, '923bba66f65bc885249c90f34078b3210b5f70d3112dd47be59e2bb7b9a23474')
ALGEBRA_SCHEMA_REFERENCES_TRANSITIONS = {
    'core/mathematics/schema_dispatch_v1.py': ((18694, '50e79d1478737ab7907fce9dad7467046d717bc7575800655399fffd7da8735d'), (19198, '58ef6034db64f1d014d187e56e1d423b73cde49796a0547c88ebbce30859b93b')),
}
PRE_NATIVE3D_AXIS_UNICODE_CATALOG = '2fa8355b6f52884127bf3cabff2f05c0df5f29b6401480520a26fafa5346d645'
PRE_NATIVE3D_AXIS_UNICODE_MANIFESTS = {
    'function.finite_sum_v1': '5de02614f010789520103191bbbd69be67a8bcb71a671edfae8aada7e6722c61',
    'function.fourier_partial_sum_v1': 'e690550c0edc5952c64ef675fb74d528b122558d8dd64133527e9dcd73e458f1',
    'function.functional_series_v1': '660b1c70577380f65fec29831bfba1d6a67d3cec4671cacd55a17cfbe06e388b',
    'function.koren_static_6bx7_v1': 'ebaec61c985269a94a8a8863473acc60e104b093845144742be4be53230c26a9',
    'function.laplace_rectangular_pulse_v1': '9d4a04fcbfc38406a3a8570945353a0c4a1e358044d1cd6039ad40e3282195d8',
    'function.physical_surface_v1': 'be7d276326e36f74759fc639620f227da82e967d3d6e83784c480caa849c52ed',
    'function.piecewise_real_v1': '1ab9f25e6b3f65a329fa3d568a5e35221ce59f2a812d074c625def73f55c7d00',
    'function.scalar_real_ast_v1': '691ff583a070cdfc11fd2b5d99110dd440fea447405a69927a94d139552ee0f9',
    'function.variational_quadratic_v1': 'ed08b4d7044d8170730312379b5682891b850338a1b10ce6d93c9877ba981e98',
    'polynomial.scaled_binary64_v1': '86f108b922611d28f294a9edb4ac21317f17ae62f0bb4c7b1fa76b051449f54a',
}
PRE_NATIVE3D_AXIS_UNICODE_SELECTOR = (307859, '03da374072deef920cbe041e0b4062381f593366c4a3b8b64caadd20e0500bd7')
NATIVE3D_AXIS_UNICODE_TRANSITIONS = {
    'core/native3d/include/native_3d_engine_api_v1.script_bridge_policy.json': ((3836489, '6e9db6803d3ff6c9fa084db79f5f05abd904ab2b7f3c28c682515be51db2b8eb'), (3836489, '9a2fac91babff2588286b36c1f9c92d1df2505198daee92b7d146ba3592fcaf5')),
    'core/native3d/include/native_3d_field_api_v1.script_bridge_policy.json': ((50009, '7e629b55fc5efb86e628427f8b6c70aed30309926e86199f87bddf783c373aff'), (50009, '32938fca25924fb76b7a579b633544c39971bbaac5f0629f40dbcac56a3bcd0f')),
    'core/native3d/include/native_3d_scientific_figure_api_v1.script_bridge_policy.json': ((77618, 'f560243855eaa9a465d6d1aebe914cb6b868e48a7e7f22040fab18951631af88'), (77618, '7c4873368a3fa468ce72cd04912b68ce1ef3dce05463dddb78877d490db9ed82')),
    'core/native3d/lib/libgx3de.so': ((1991400, 'e344633ea23e3e5e102eb94e46002bd43027c732305e0203b88681db5c89b757'), (2004048, 'c29718f722562847b393c94e76bb3812259447c8845ded3ba120ef14b4644a8d')),
    'core/native3d/src/native_3d_engine_api_v1.cpp': ((290775, '06c4a23522b15b10894a917b613933ad701e768b04965428628ecbc54dab890e'), (290832, '903a76c6ed65de1e12a0835a298213cedd58aae495bec69ed9f5aa11759b9325')),
}
PRE_NATIVE3D_SCALAR_FONT_CATALOG = 'bec6decf1f43c132cd6e56c5aacc965fec8f8c920ff2f885e26f816aeb54b2dc'
PRE_NATIVE3D_SCALAR_FONT_MANIFESTS = {
    'function.finite_sum_v1': '383bf063bd1aae79c89e17a6f87c3e7fd66963c4bc4b1ebabbd3afd2fdac2f84',
    'function.fourier_partial_sum_v1': 'b974a6a7876318debf311f7a5092b6cbfd5d17220068382fb64161892871a4e9',
    'function.functional_series_v1': '53c54f032ffd500ee696c9517f32ff302a02cbeae77d34d01a021e2ac0f5463e',
    'function.koren_static_6bx7_v1': '5cc39d9315d5b1f3009c4f572a62af88125ad2e8bc64302c42a7ef579154f675',
    'function.laplace_rectangular_pulse_v1': '96bd1da9f5ecc4695e049b632dc0c5ee21df56611f0a7c1deed17e5700847fb0',
    'function.physical_surface_v1': '63e98ea71d0a0aaf19b619b7e523f813d7389d9dc07318853958aca6e2b684e4',
    'function.piecewise_real_v1': '765d120b341810ec988612f16afc404d1da78fbfbce4ae5e7c508e8f72431dbb',
    'function.scalar_real_ast_v1': '21f641865b770e669f8d49496b9f6bcb0d82b42c788af296f5d6d3474ffec645',
    'function.variational_quadratic_v1': 'cda495d34b4ce5cb361fb827ad5dba86193c7f8a84fd7e2de3f59072f3f10a5b',
    'polynomial.scaled_binary64_v1': '81ca0e1d1394232b682da9ff26f6d061cc0b58d4709264b101c10ad055ae4e77',
}
PRE_NATIVE3D_SCALAR_FONT_SELECTOR = (310776, '9a5f122711ae4bc990027d1e5e5c40cead1c8eb19598bdcd66729b8d71d364a0')
NATIVE3D_SCALAR_FONT_TRANSITIONS = {
    'core/native3d/lib/libgx3de.so': ((2004048, 'c29718f722562847b393c94e76bb3812259447c8845ded3ba120ef14b4644a8d'), (2004216, '43463f854a0893479cff9198915d97c905cebc44e8cae2001b9302bffcdbfb76')),
}
PRE_ALGEBRA_DEPENDENCY_SCAN_CATALOG = '6e0b275ac63bac0ae27cdf861af79371eb68adc47d479f1c4bfecfda93245d00'
PRE_ALGEBRA_DEPENDENCY_SCAN_MANIFESTS = {
    'function.finite_sum_v1': '7c2d2c28bb38f830258700162cd4ece94146f898d1add1d39feecf9f351fb70d',
    'function.fourier_partial_sum_v1': '2edaea85a45352e1073714aa57157d886e7ee8ca030f017223ed92b00fb4938e',
    'function.functional_series_v1': '53fcf8df7f67a571c2e824ed5f8e5b9f50973c817819dd7719b9765616109f2a',
    'function.koren_static_6bx7_v1': 'e90b314d084463688242b2903b53015faca627c47b712dd0af7ff7c7b9cd7e3c',
    'function.laplace_rectangular_pulse_v1': 'd7e750228626999849e045e6d4a5a5ab4f207d7b6bdcecbf7ac8602d4261007b',
    'function.physical_surface_v1': '3548ba41157f528e3f0c70e4b8ec8b9fd861bbf7f947a7192d2eec1edeeb787e',
    'function.piecewise_real_v1': '5f084c9c1dca57cc600146acadf57ffe37e0447db72aa96614b7002efd272b3d',
    'function.scalar_real_ast_v1': '1ec581b06204871ca0dd677f23ad4b92ad12fe10b2e8a424409ecef05c174231',
    'function.variational_quadratic_v1': 'eb7294d4e3ffb334c4977d914848537f11f633eb546cd4e084e3b33b17633666',
    'polynomial.scaled_binary64_v1': 'c134d5efec118bc962f7a6eaae4318ca49ba3496d3de6ed69b8e6ac14b527861',
}
PRE_ALGEBRA_DEPENDENCY_SCAN_SELECTOR = (312751, '89213e25ed1e788b1e0cb70a251db65ae0c6f202c81d27a045598d78bd2ab58b')
ALGEBRA_DEPENDENCY_SCAN_TRANSITIONS = {
    'core/python/gxtxt_installed_provider_context_v1.py': ((14078, '5e1e8efd79ace6f8480893b54e85e47ce20806b0628edeb55525d9635db9c6e3'), (18549, 'cb72a107b32a7d1ba82b6a33fa03bc11c59ce0d449574dcd40c7f1b4590737cc')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((30967, '8853caa1183814b4928be39b4ede0670735a2c26f53a59e63964f5cb090d0500'), (32319, '3f65c333eb238b817a9e2dc130b5a406297238c7a0d6bc4636e6864b3ecceb43')),
}
PRE_WORKSHEET_TABLE_SELECTION_CATALOG = 'dd91a1d763a9145ea26e87fd9383aaf1bdddb6dad6fad56478b7cd94fb2fe582'
PRE_WORKSHEET_TABLE_SELECTION_MANIFESTS = {
    'function.finite_sum_v1': '11610e64d66e78601c01c7b6af9ff7c69a30a3d1462c6742c33758904042f269',
    'function.fourier_partial_sum_v1': '9ba611f8a4085bd9d3e018858937c21cff3eff86d2e4626baf1c411c5ba5e213',
    'function.functional_series_v1': '87e42fb7ee775b49f6756aa2ae3cb9a7c1d4dfadd0a54d16780f0b8c015ed0a6',
    'function.koren_static_6bx7_v1': 'fdea48820387e9e7ccddd025f838d2b2a5d16988c43e7992acc281703c0c7684',
    'function.laplace_rectangular_pulse_v1': '392bd47f01b1f31ee3defd9a0791723c8fbb33d6d35c2920faed9b3b91866666',
    'function.physical_surface_v1': 'e2367bf5f6e8ed0c270dacbea309370a7b83ef0d792dde273056c46ae8e69d5a',
    'function.piecewise_real_v1': '86ac4097550e059f1a42f69b50bdc82c16505285299c404db6a10dafd8063212',
    'function.scalar_real_ast_v1': '1b93f9a6557bee2435db865eee6201255950441553ec5e967e4edc9d5134fa0f',
    'function.variational_quadratic_v1': '4d5d7a5584db88744ce3d00b52a45b7cfb0b60b9fbf2e0557483e7b4355bd8f9',
    'polynomial.scaled_binary64_v1': '4794c0c157a7c42f3570d9271c2cae654321f32f533869a312b4678fef0e2f57',
}
PRE_WORKSHEET_TABLE_SELECTION_SELECTOR = (314986, '31d56ac4ddf02c7d7322f399e65e5dd7773a375e9eec682c01fd1cd7f1980215')
WORKSHEET_TABLE_SELECTION_TRANSITIONS = {
    'core/tcl/dataset_publication_api_v2.script_bridge_policy.json': ((61129, 'a39e899b45cde7d1bbeea94f27c566b918b5b432d23b491bf31188dce7ae602a'), (61129, 'ab31acda4381ed0f049904aa5a06814a4c25ce19cf8f4180b8b74656f4249a98')),
    'core/tcl/dataset_publication_api_v2.tcl': ((86284, '2881f6b6944a319a352974f1799f1c348155097581a3606b2ae3a8e8880f6ab0'), (86403, '83325fc84aebdae79d050eac8839b5c2c473bb21e98e5b994bff324ed507bca9')),
}
PRE_HMS_CSV_OWNER_CATALOG = 'a4ac3529c7b43ed94baafeeb6b3b5daa67bc0953382d162672e34ef521cedf28'
PRE_HMS_CSV_OWNER_MANIFESTS = {
    'function.finite_sum_v1': '7bdd34781610322c8b62ca67f241a76b24067c9e6cf3f9058b1781b9a2583249',
    'function.fourier_partial_sum_v1': 'e6a373b16d004e27206a16f39054e80b6cef339d1f1fd905c8e29f0eb4cb7886',
    'function.functional_series_v1': '0d8f6248e96ec86c60dd7aa6025280ae7844c292bcdbb5d633876345dbae9f1c',
    'function.koren_static_6bx7_v1': 'dc57ef0b067b9edef1b6ad3c87f9117688522cdbb8c3409bbb574e04ef147b0e',
    'function.laplace_rectangular_pulse_v1': '7e5f2e1030d4706858376534c4a0addf6fbb065f50ac8fa66e7f60ed673ac4ac',
    'function.physical_surface_v1': '210dcc3811af30bf6eb83059ce78b7ddb450ff9f0891e1d8eecad90eb5c03b37',
    'function.piecewise_real_v1': 'ccf0d999f286a7edb3bc4ed79e82302ba2e0d980c85222c4357cf20c86e4713f',
    'function.scalar_real_ast_v1': 'aa17c7fa80e7fb989d4ff0a41141b844e845453a93a9c18b6554dee55eb52316',
    'function.variational_quadratic_v1': 'e9947c0a827acd1ad59e4fad4e255f22870ad6993e9b34a129ae8bcba0c8c411',
    'polynomial.scaled_binary64_v1': '87a488ad676596af4c260f8f138e387ed38f87a786fc73fd99dc23c108e28b92',
}
PRE_HMS_CSV_OWNER_SELECTOR = (317252, '385c16ad31a5cb217a73ad2d82a4accb3e773a3c9797afd7b26e23961b56efc2')
HMS_CSV_OWNER_TRANSITIONS = {
    'core/native2d/bin/gx2dtcl.so': ((1800608, '9f7f31844f3d892288f16207b32effb9b27c2260632efc1e5a7f2a0d834c6e33'), (1800872, '1249bf591c98c5e90b30f3a92f2636648a35d6fd885d92f54c85084663ab69b7')),
    'core/tcl/acquisition_handler_api_v1.tcl': ((161861, '253c31c3926132c187d9355d87d3fb0758ffce8a963b3aa21d011abced231b5b'), (162358, '3622f8ee5d9cefc34db13eda6dc8c2212115ffe3d1021146f5372706856ee1bc')),
    'core/tcl/canonical_dataset_api_v2.tcl': ((71782, 'ca382f804b8b7c3c910f9cd8b3a0c94b9aafe53f5bec3abe7ff39368af038939'), (71873, 'dc178467478a4341fe14ead1b8c10c742529515c1f89a77f1c0e1a3093b42d1a')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': ((20894, '4325b3690eca596bf494258c70b057524764ad24d9842269718f6450773d03e4'), (22838, '14dcef6ce2e3c3e4a3f09faf5f2623239274de0fc450bb68d8382a439da2618e')),
    'core/tcl/dataset_inspection_api_v1.tcl': ((50017, 'cf526f800efba36c462c2c0bbcd1652e9021ce4e17c925e498171e73aac255ce'), (50035, 'fe4db98025ac26a911f1602e29c1afb0c96784883188daebad0361518b088e98')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((28996, '5df4786ea39378633e8137a9bb9e3c34af57a23769ab4d07a69eb2cacb0a96f2'), (30074, '409477a23c1aa5d78e06bef5606ea727de068547f3abdd53272488999614cc51')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': ((66132, 'f3fe1703c90724c1096eb7ed95e9f56612f5b9fcdadcc9a250fa0b914cc45595'), (66924, '3a5fe95d30e07e60bc17c8e4b9b2162ae8d279d0dbb950fde6b2c29131c74c69')),
    'core/tcl/module_api_v1.script_bridge_policy.json': ((4602, 'b4ec92a6df2adf6f70351ca2ff5b51f82b7284385c51d0e23a97500e6c156d0f'), (4602, '534161c8362188ce846b71862239bc7cffbdc6a61787bc1644d5d5b65345e3b1')),
    'core/tcl/module_api_v1.tcl': ((355113, 'a96bc85455da623fe77bbc11c0da65cd4a19e91256aaadb28129a60f353098f7'), (358737, '5efe6ea85fa58e2693337b349a0381b6b7657d568bb07576e5a9d85dd31e8277')),
}
PRE_DATASET_NAMESPACE_DRAG_CATALOG = '27f7594554656c35734995035d0a5012380a14ef9f587faeb0abf83090e26174'
PRE_DATASET_NAMESPACE_DRAG_MANIFESTS = {
    'function.finite_sum_v1': '32e5ada5069dc3e890f5db087d0d7f95441673dc50e322c1079fc99e989a4c4e',
    'function.fourier_partial_sum_v1': 'df97e2f68b17d431b9e5e64f764c5da3323bc03d46a110d10cdbf45b17a4ac8e',
    'function.functional_series_v1': '34ce655179ac1122dfaf335cf029880c5334ba660a6f999e5e0749690466aff8',
    'function.koren_static_6bx7_v1': '7258d5e58c6fccc7cc6118621b6856af74b59c6c705324403f96ea69aba4ec01',
    'function.laplace_rectangular_pulse_v1': 'eb19a1ce1cf2ef1b92916f2482f041c0ff654379c2b4f0bb911659cd3cd7da26',
    'function.physical_surface_v1': 'aafb900e98ba47dfdbc20e522f2e8bb02dbf9c7a79a7857efd196f0ef4d26669',
    'function.piecewise_real_v1': '32101208ffd3e2786820f6ef6f643b173df1212262996b531879856f88bfd9e2',
    'function.scalar_real_ast_v1': 'a15fc616976e4c02dc3ca0c6c4c0553bdde0ec88c590397e329243bc57035a27',
    'function.variational_quadratic_v1': '5e53fc3d2a356112fc79a6bbf43552e9f158c3361b37ed9ac94d7dfb443fe93f',
    'polynomial.scaled_binary64_v1': '63d2f1ee86aa9d5563b9983ffb91c466522b628fff6d2af2ebac05af25b675c4',
}
PRE_DATASET_NAMESPACE_DRAG_SELECTOR = (320815, 'a4bf9ab78c9abba5a475670743bd21b81a3e9f3a7c80802a8bff488b3c233472')
DATASET_NAMESPACE_DRAG_TRANSITIONS = {
    'app/dataset_page_actions.tcl': ((22015, 'c5d38da4ee2bfc61a7dbdc18d4b699c1a5a1b4d81425458222e7ed63e6938889'), (24546, 'ae2fe51fc6fc30faf779060051b62d5ed3d3f9d1d963c0cdac488098ef9e0e85')),
    'app/gui/dataset_browser.tcl': ((62166, '344724a921f632746bfcc7a323d8d2d01f38857ff0c2683026779e5956dda7fd'), (65114, 'c3de3a75390c3bda3abaa288317773201a29f083619670c985b9a863e8c2c533')),
}
PRE_CURVE_SOURCE_ROLE_PROJECTION_CATALOG = '5230e6d3635c3f271fb5d71e1ef8aef89f5765bc77028bd5de656e3216895779'
PRE_CURVE_SOURCE_ROLE_PROJECTION_MANIFESTS = {
    'function.finite_sum_v1': 'd58090f7605a77c74c43c75db15c482cef99f5495854b11d1199d5b30fc29f73',
    'function.fourier_partial_sum_v1': '0a033bd402a03f48b090a806b1dd8159cb7a9ae62e65e81cbd9a3519875827d2',
    'function.functional_series_v1': '67f56b5b5a72f077f162d54513ec5de863189aa4ece0ad7b0e17b151f66d2fc9',
    'function.koren_static_6bx7_v1': 'e4864965ff95536a467f3322620a1be7319e7cca620248043085a695a481e48e',
    'function.laplace_rectangular_pulse_v1': 'bcd84e10b25575416747e0c30fd73482c29fdb9da8dd23b04da519638374a4ac',
    'function.physical_surface_v1': '2eb54a25a33210430f1603aa344dc1ae555014261eadfb3a3544938cfcb1e92d',
    'function.piecewise_real_v1': 'e7408761f156c1902cf071056b5ac0ddd72e50e4b8ae7eade8246e0a1cfc2a4b',
    'function.scalar_real_ast_v1': '474a6723426ba6e2a45638bdfb42894a1e1760d13d581a458cdd08b07ed11676',
    'function.variational_quadratic_v1': '92abf5086f55c217e8a6efb10e1d509140ecf9211964623639068106b241abda',
    'polynomial.scaled_binary64_v1': 'abf30df44d7b9c59ef889706866faf1a4a77b54a6cfe4dae1a6c8a682421a49f',
}
PRE_CURVE_SOURCE_ROLE_PROJECTION_SELECTOR = (323000, 'f94a0de5252a03b55bb32280a80650ff0594393b573d008420bc764a15e40d87')
CURVE_SOURCE_ROLE_PROJECTION_TRANSITIONS = {
    'core/tcl/curve_source_api_v1.script_bridge_policy.json': ((7080, '025423d1a0674f244825000b15d91b10e61f2e9d8bd8e5f49695ad58fc9c2879'), (9745, 'eb90ac82d0946fe4f44f1195ef9111a170129b8b1a8049f8a5fdbd47501b8418')),
    'core/tcl/curve_source_api_v1.tcl': ((50612, '4bd50229d201fc38ffd29e255e88c4d0bdefb751c398b5ae9f4bae3bce77d2d3'), (52296, '0b2afae2d8d2ca89d9b6d6909663a68b58e36b0ce0133b4064abe6033c33f22a')),
    'core/tcl/curve_source_display_cache.script_bridge_policy.json': ((12801, '07c788454613c2daa2c7d6d6c581759b9dd77dac6454dc52a241a42e434dfc92'), (14309, 'c71df00cff7ac250e40f07ee76c4d041c1c06a5222f253807ddce7ccad6c7878')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((30074, '409477a23c1aa5d78e06bef5606ea727de068547f3abdd53272488999614cc51'), (31182, 'fc2e740152d0b4d100c4b888ed5bc034974161f052f33336c5245133ec15ca6e')),
    'core/tcl/dataset_scientific_read_state_v1.tcl': ((6248, '06ed0602dc4d61b1b48629d213299929d52b3b5a0cc728d3d110e2fa5e25c499'), (6277, '260169a3962651c96b5e2c8c27d875b429a6ea2c5918385dbe11f671fc8e522d')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': ((66924, '3a5fe95d30e07e60bc17c8e4b9b2162ae8d279d0dbb950fde6b2c29131c74c69'), (66972, '79fe54d254bbea294bdb33c6aa84b76f86c16b7b99f168b6faf6bfd91aa23c52')),
    'core/tcl/table_stream_api_v3.tcl': ((20570, 'b3bdccef4473a38244a5d08e0b796ea75a035bea0532b6abd591331528fea894'), (21258, 'f204ce1de8e40c0773688cbf5960de77adb7c8c56004af8ab5b73529f50947be')),
}
PRE_CSV_HEADER_VARIABLE_NAMES_CATALOG = '840dc7c1d31dce13855cb06c48757889b33dfa7f0f808ce0fae386b7088a1cf6'
PRE_CSV_HEADER_VARIABLE_NAMES_MANIFESTS = {
    'function.finite_sum_v1': 'aa78e42915f92cf088f1ba366356b7ceb9b99fd3859017fcdf48cb16b08d6746',
    'function.fourier_partial_sum_v1': 'a566dbda66522801c056e139d6412caceed503def16025d809bc233152c67a05',
    'function.functional_series_v1': '6209c3e742d5469b4e481166f79408d5a23e97eb2bf43b5aa9ceedb4ff2b44fc',
    'function.koren_static_6bx7_v1': 'eb26c0d3af9402c20f222d3307def4653cc8a557208326dec6270b9be3af2795',
    'function.laplace_rectangular_pulse_v1': '02ae2bbaf5a71c7e22cb5438e0e7d763b9a51cd6360ca9ecd7586ed2a16ea05a',
    'function.physical_surface_v1': '70d5f9672ac8d9966d363f8d74dff6b4fdf1f2fab21811b7f121e7f235d3730f',
    'function.piecewise_real_v1': '745f69adf2e87c5096fa88e0640ed302a158f99f089d7030b62059c541a45439',
    'function.scalar_real_ast_v1': 'd31796ca3d0ad2206d32865b8464802b33870f16f8a13a6f27c44a0ee0e9de35',
    'function.variational_quadratic_v1': '79c0e61fdacc4364e05d76642b241755965bce6cc9e9d6e0eeeb5357fc3fd036',
    'polynomial.scaled_binary64_v1': '9f425fe5774a6be7531bd24f3d86c3623ba5dd362a4ba7cdfa5905422271cc00',
}
PRE_CSV_HEADER_VARIABLE_NAMES_SELECTOR = (326354, '8a2f81694e63fa42a0d1744a7a5705ed1621845ef5ca1b947e9e13329f2e5513')
CSV_HEADER_VARIABLE_NAMES_TRANSITIONS = {
    'app/configuration_manifest.tcl': ((18471, '1aa79bdf43bccf2e80246ddcb9620063e5ba1f41a837928e26176b75304aa992'), (18876, 'da2fca383f00835b3ed45005e00a3ffc09aa79c21a5e681aab12e76ab71eac6e')),
    'core/tcl/acquisition_handler_api_v1.tcl': ((162358, '3622f8ee5d9cefc34db13eda6dc8c2212115ffe3d1021146f5372706856ee1bc'), (163392, '94cae1689234632f3c47de2144148768d1e0d3c19f068a89970800a3f46de8bb')),
    'core/tcl/dataset_inspection_api_v1.tcl': ((50035, 'fe4db98025ac26a911f1602e29c1afb0c96784883188daebad0361518b088e98'), (51757, '34885cf84c56b096142608dffa286880f2b1d4fd807b8f02b5d00dce2c91172b')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((31182, 'fc2e740152d0b4d100c4b888ed5bc034974161f052f33336c5245133ec15ca6e'), (32321, 'd545941422c5a9fa7c4ab705a56ecfeb87ac07755283a96b23f02fc54c1a50df')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': ((66972, '79fe54d254bbea294bdb33c6aa84b76f86c16b7b99f168b6faf6bfd91aa23c52'), (69206, '84d7f4734572e236a6bef0a4f05147aace565aab6a143ad8471789e8746c3f4b')),
    'core/tcl/dataset_viewer_api_v1.script_bridge_policy.json': ((17039, '26fcd68f0eeee85498fbad1685bd3a8e5ac391112e98c0b105d99a41796402c3'), (26280, '0d3a8a785c29caf7094bb8b834f4a5a45c876a94e7e63c670f317d17174fa9b7')),
    'core/tcl/dataset_viewer_api_v1.tcl': ((94543, '114f0c8855ea703d2ae206a448d64a792ff8893e85296e63488ebc3889027d33'), (94185, '5d360dd1806306a033107378f991634894927a4433526d5cc7a95d4ee1c2403c')),
    'core/tcl/module_api_v1.script_bridge_policy.json': ((4602, '534161c8362188ce846b71862239bc7cffbdc6a61787bc1644d5d5b65345e3b1'), (4602, '54b3579fe988a4b8809e5d938f79e901650f3bcecdc7c86c5c05bea5f214346e')),
    'core/tcl/module_api_v1.tcl': ((358737, '5efe6ea85fa58e2693337b349a0381b6b7657d568bb07576e5a9d85dd31e8277'), (364698, '94f5cb6149a42a93db53eba4a97484069599e702705e941bcd6a98df71549b18')),
    'core/tcl/native2d_viewport_curve_source.script_bridge_policy.json': ((6976, 'fdff9831105a6af24c3665b84efa6bc34cadbfb622ec86aaccb32372abec3dea'), (9163, '4d9e205636c485fb72e0bf1709a3f761d7d113e3e5a9a2671dad3e39e8c478f9')),
    'core/tcl/native2d_viewport_curve_source.tcl': ((11744, '26d5d31dc8855428e13e35cbb87a96cd8bfcd087f0a2197fe3b34060b2ee4b76'), (11697, '663bd5bfef51786e70506f41e41fe21ec1350267285ceb189543721363028903')),
    'core/tcl/session_inspection_api_v1.tcl': ((34378, '53354c5b5a3f00d092ea2c9425478edecafe04920e72b985c7c2c030400cde82'), (34448, '2ad923ce48a2e4b72cbe0fbcbbf05bdb3e907a1dceb985a51e48d22d36fd6bf9')),
}
PRE_SPATIAL_ROLES_SI_CATALOG = 'b36ba0fae8bd9ebb0c23f0c5f4070944ef41a4ffd25bacd86714a2fa2e4d3767'
PRE_SPATIAL_ROLES_SI_MANIFESTS = {
    'function.finite_sum_v1': '46bcc32773e6a03679acea67427940e0d3c488933c1c3367c7aaf20628535cf1',
    'function.fourier_partial_sum_v1': '86660f1596101e44c5e842bef750505af0662ef840242995d466d8679829b9b9',
    'function.functional_series_v1': '9d8600305c09a7a7cbade57e8f48af579a81e0acb257fb70fd0119487b8cad4c',
    'function.koren_static_6bx7_v1': '53b147208f64734b1c149726665d207c2729f84fc91e18ff555f9c48d934ecb8',
    'function.laplace_rectangular_pulse_v1': '50f171611f80a28d20e4c2f35fd5c259146bba30496f56a203b5eceda8de5cf7',
    'function.physical_surface_v1': '050f198c913643265fe9adb991a0b1e848e33786e0b2ed6d39975a919353cc4a',
    'function.piecewise_real_v1': '35a4f06b97fec1f216093aac940ccad9c80052a742305243ff60107bbc7db23b',
    'function.scalar_real_ast_v1': '5dde6ffc071bbb5117ddc211b3daf5b2296afdd2ae2c99908432e6eb5d1e0831',
    'function.variational_quadratic_v1': '7b839f4876fb37a0efd8884a3a0326ad7a5e910ccfba1fc23174d6108ebae0db',
    'polynomial.scaled_binary64_v1': '799430a4e13ebe2291491ace2a1c44cf8fd0942a6c0867ba1fd14cab0767b335',
}
PRE_SPATIAL_ROLES_SI_SELECTOR = (330689, 'f52c9a17a6909275b70e351c6b691e72cdc592f76742881e90e97a84b2c2b118')
SPATIAL_ROLES_SI_TRANSITIONS = {
    'app/gui/acquisition_page.tcl': ((31636, 'aed33b10637ad481b4bc97986109c7db8198efb77022c07807deb98e8797a346'), (32252, '521b17afbc30e795d1ab20d912e796ade584a3da7d1368c28376bdbf5568465e')),
    'core/mathematics/unit_type_semantics_v1.py': ((19920, 'd1a000038430fbc244ab6acf13dcc3584b86365a03dd96c2042ba653199d27b3'), (21952, 'e70c151681f82ee205d612ca0370fe173d5142e66156b157dbee00dfc9ce9ef5')),
    'core/octave/units/gxtxt_unit_parse.m': ((4015, '1cdb999326a192600ec99a3c17759556a9633f5441b2bccc0c49fa543572a83a'), (4773, 'bdb2cc62ed3785eede8a8ce52a3c8df6db8256fce956a694b0d86226f9f7aba3')),
    'core/tcl/acquisition_handler_api_v1.tcl': ((163392, '94cae1689234632f3c47de2144148768d1e0d3c19f068a89970800a3f46de8bb'), (163695, '66dc8c198eb3781fa0dd54f0d5b973fe87cc1ce2e77bd4eda0d9b59c25743696')),
    'core/tcl/dataset_inspection_api_v1.tcl': ((51757, '34885cf84c56b096142608dffa286880f2b1d4fd807b8f02b5d00dce2c91172b'), (52702, '57426109a1cca7ff24cf93ac1787e027e50f4cf0c1c4e0ec848dd4e503c41452')),
    'core/tcl/scientific_plot_framework_api_v1.tcl': ((64631, 'f5d294452b67273f3bdd7bf8c63beb0f49ecb61c13792d36542d5c0cc1ba8ab6'), (66259, '14d24a184e65f04bfe691e828c774735515fed663fa4766aea2949cf2efb61ba')),
    'core/tcl/semantic_registry_api_v1.tcl': ((8145, '8d39d5b7faed4d0a5fafc2522854d6072584cc6527e80d8a753b9a1c0c7fd189'), (9495, 'b16f58845548f7a650010de455d89527056ae1eab2c645444f7fec36a3912cf3')),
    'core/tcl/unit_registry_api_v1.tcl': ((33387, '9940bff446813198c633d3700c9b2c2c9a5c1714ac6408a6cf01564212dd9d7e'), (33704, 'b818c4a9eb4e02cd21493947394394a7fdd7911c1a4d5ffa3d95d5527a005d62')),
}
PRE_ACCEPTED_FIT_FUNCTION_CATALOG = 'aba6119926e92d4c5725fe6f259588db3f0194882204be2e413a915a39465199'
PRE_ACCEPTED_FIT_FUNCTION_MANIFESTS = {
    'function.finite_sum_v1': 'c65df6755e22b775dd624ed4a94a4687a99ad5e5cd61a419eb8d62c073cfa883',
    'function.fourier_partial_sum_v1': '91429ff6a77de281fbb7913d8f634f2443683af5038ef4554499459da0e10860',
    'function.functional_series_v1': '6ffc4eba43e69f9a54db01ace7dde283f51a6e6d419d55bf4d1f866ab6d11cb2',
    'function.koren_static_6bx7_v1': '85a5f69dcc80f16364f4d0a3a060f5ed528122ddca2b669006f5e16abf8598ed',
    'function.laplace_rectangular_pulse_v1': 'c6943c07bfb251c83ddbc6e00e0f768106e8c5a2660cea7779f8a191fd14f8fa',
    'function.physical_surface_v1': '8ea6bbc9ae0e83ddc280c614eefd02d2bf28926fbaf7bb2f373eb7da613fc902',
    'function.piecewise_real_v1': 'f1cb6e3a2b91edb2878bebbedaffbfa4822e18e12d8375a1dbc15ecc746b890c',
    'function.scalar_real_ast_v1': '8530289d129876b93b48885fbe2dd7021aca475b5d6456baeb214c339ee13929',
    'function.variational_quadratic_v1': 'be41f553f2395336e21c36e872516540566bf8cb0ade97f124d2a246a9bc2cb1',
    'polynomial.scaled_binary64_v1': 'b1edaafb392e0e621f1b0c8ea1c98c21aa051f6b0976e4508931ca62b6af15e7',
}
PRE_ACCEPTED_FIT_FUNCTION_SELECTOR = (334428, '1b7c1290e211eefe139a7efe57af71b75335e1a8432dee1ee4e134de697dc0ac')
ACCEPTED_FIT_FUNCTION_TRANSITIONS = {
    'core/python/gxtxt_algebra_samples_v1.py': ((4275, 'a5f5c2a3eb61673e34d076c5c1e1d7d5a554d5800b59500988f78ef8a4703995'), (5656, '370ce69df0d7de2e1c37ee97c590299607718052d769bc82168b9a9c178d2ffd')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((9650, '112ccc12c985a929fda0289cbea77643d828f5c7146b9f4736e02d113152d090'), (10701, '74ad46a8d5ef965c0595930c512b0203953f0c9fc5ff55a9654b6c1116a324f3')),
    'core/python/gxtxt_function_execution_v1.py': ((33599, '84b4d003935ee37b5b09f3bf135d549b455df3ac3cba8c406d815b577bd85497'), (33897, '1ae43f6a0706be1fc28fde3209fcb9af93063741b9787f84f320bd288285b812')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((11827, '953269af81ee6a3ffb9cd82ea46685955b49212066fd6d79291cf0c1d7287fb8'), (12610, '90dcea0385192f362aec2a964164e2b86490438af2a49550ba3fb4c56c603c66')),
    'core/python/gxtxt_function_object_host_v1.py': ((33353, '22a78c1a6a90b76b511a6a501e1b1cccf0e1dc077589104da79a182f76aa72a5'), (34121, '26e1e706195b3b54bdc57e8a539f587e42c42b4fd1520616bae82bebe1351ad4')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((38166, '47374e7527c9aebe48f1864e2231ffb2add257e657f3692ad23b730ffdd984e3'), (38257, 'fe276f20517e872cfd0a31962971c9a7d8503189d539d47fed816ba81168c015')),
    'core/python/gxtxt_script_bridge_server.py': ((66298, '874b5ee143a230f5b050266667103797fc91c49d1c0489bcde382476aca2b0a6'), (66417, 'adfd7053f57f746b9179abef3154a9986875a47c05bacfaf228e615a89851e60')),
    'core/tcl/mathematical_canvas_v1.tcl': ((39753, 'b452cb477c86e7b65c81cfdd6a3e487128bafaacc89c3a5e42dc84042964345b'), (40481, 'd6ef9c60a3c147d1fe37b545929585a8bdf1adb48d44bf08a95996cd5721e4fd')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((178902, '4ca66f9d7e43d0323f65993a18eb0cf9d023b90e6ba60855382448ced13acd81'), (203544, '5a09c891b149545badff9a0383100bde52118318047673359a52e463febaac5d')),
    'core/tcl/mathematical_function_object_v1.tcl': ((27298, '00ec114844da6cc8c510ac8e06f09431fb8f6b8a19b9ec882e47298fc4c38330'), (29487, '9c7679761f32d4310ef0a7b0a53309af5c5cdf092e9a878c9160cb71d67ee32e')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((18704, '78fedf9a341902017aa35922213d02301b568d7bfdcf586dcdb351624d51af6f'), (19360, '8df690f2f307c66715103893c99d048fe0f13410e45e0d6df432bff5996b02a2')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '374beaf95734fd5839290bd9a1174faf41556e9d675686974e0d09548d694193'), (14312, 'ab428bb89e3d9d19d391f0395fb3248509c253f1a763da7d0bab51cddbf9bb7d')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '374beaf95734fd5839290bd9a1174faf41556e9d675686974e0d09548d694193'), (14312, 'ab428bb89e3d9d19d391f0395fb3248509c253f1a763da7d0bab51cddbf9bb7d')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((22924, '1f299a68107d1f904d84a4d87eeb02e621e78928167995d95ca2e1c077b5a756'), (24230, '0053fd965893c00d3d889c035a9ea192cfb40e8936d6f3f8a1c47353a4fca982')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((47468, '2df5a7a8b005b177d8cf7fc819a3ff959058d42d268362977e0d2c2cd2ac0d68'), (50733, 'eaafbea419db734b55f2ee4e7b4466b33b6d3e69824b05b8e42b488ca1b231d3')),
}
PRE_MATH_WORKSPACE_DECLARATION_CATALOG = '8bcbd98055642dc7d93ff8e9c8ad36101653c2fbfdbec21f36562a2526ffd74f'
PRE_MATH_WORKSPACE_DECLARATION_MANIFESTS = {
    'function.accepted_polynomial_v1': 'cb7e26b6ddd3ff600ec793edff8212b9da5fb6b5647eeb322f3be13132291ce6',
    'function.finite_sum_v1': 'fe648448886547025daf754e9ed3e5e6676ab304bd6739bc583e1fd29884416a',
    'function.fourier_partial_sum_v1': 'dcec6fc64a6efa1a2abfb80d9241d3372cf5852d954a9084b400fe9b283206ee',
    'function.functional_series_v1': '7fbc33d49c490737a34e734486a33f733ea43f85604d983a6579d35d7a85175c',
    'function.koren_static_6bx7_v1': '2af15b964b2ed834abe186a27b41b3be596af16ffb6d97234ae5e972306d94ef',
    'function.laplace_rectangular_pulse_v1': '762158f40e87d2d22c31754b8540d437d9339ea7e868895fb04f5e7938a3cd0a',
    'function.physical_surface_v1': 'b05238e7bdcb7c265e687cf0897f249d52bdb4cc665e9cc744aee1e9eac5ac75',
    'function.piecewise_real_v1': 'f84d661662601c2d0aa8cf2ee220f694a4b7b2d0ac5d1f81b485b89155db37c2',
    'function.scalar_real_ast_v1': '07611c9b3b59ac87e64f19b49f66f334f104e0be47cdea212ea21d7ff604be45',
    'function.variational_quadratic_v1': '828e6e2f1c8f69d90288fb8398f6789d3c78eebf3ce02f729008327668f536da',
    'polynomial.scaled_binary64_v1': 'f604db6fa8accb7338531a44614c0a4e335db5a2fb23a2bb0d77c051d6e816cb',
}
PRE_MATH_WORKSPACE_DECLARATION_SELECTOR = (339656, 'dce36dc3a1441570a81f8b362609badd489ab18eb1898455aad4f0a25a77acea')
MATH_WORKSPACE_DECLARATION_TRANSITIONS = {
    'core/mathematics/ast_function_inspection_v1.py': ((14637, 'b8c3d7091c5d22236c52d332e88f24be16f24e2cad811838315458261bd2c17c'), (14927, '9316a00a819b3183537b811ca3cc7da45359683634f03bd043da2aa74253cf0a')),
    'core/octave/units/gxtxt_unit_expression_dimensions_v1.m': ((9437, '98655f97d1370cb41c58b07a2ede5675d2fe437b113c4626482dab8c1c5bdc9d'), (9446, '790ce26ac031ee9b23cb1a4833967cd5431c8425bbf2c5450a819cae82b357ae')),
    'core/python/gxtxt_function_execution_v1.py': ((33897, '1ae43f6a0706be1fc28fde3209fcb9af93063741b9787f84f320bd288285b812'), (34057, '57441225e783b25aee56e4237513c304b6863fd247eaf62c81af2a740395e31c')),
    'core/python/gxtxt_function_object_host_v1.py': ((34121, '26e1e706195b3b54bdc57e8a539f587e42c42b4fd1520616bae82bebe1351ad4'), (35688, '0b58d3a02de82e04011134fcde8ec5b2b79f22f68092524acb897709bc953e21')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((32319, '3f65c333eb238b817a9e2dc130b5a406297238c7a0d6bc4636e6864b3ecceb43'), (32418, 'b0769b78d056b890c553be230307b6915b4a082cc3cedf4dcf2f43c211f8631b')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((203544, '5a09c891b149545badff9a0383100bde52118318047673359a52e463febaac5d'), (228814, 'ef33190a7b242444680721826868a7c32b68f4cf63b650a13424fc2e506ff0de')),
    'core/tcl/mathematical_function_object_v1.tcl': ((29487, '9c7679761f32d4310ef0a7b0a53309af5c5cdf092e9a878c9160cb71d67ee32e'), (31255, 'a7c108a4cde405531d28c61c67dea9bf3d944c3b47efd13631445ff133d1c108')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((631212, 'e708b5e376b0ebe84fa33839f2ba9c13cb5526cd4d437b7ad92520443af746c1'), (674463, 'd8c90e3db3c5ced17957f6a8ad1814c51d85119eb5980abc49a8e98734b23011')),
    'core/tcl/mathematical_worker_v1.tcl': ((42855, 'e410247a0f75d429eaeeaec5b716eadaa9823e459eae66ca4811aba580a72fdc'), (43040, 'ecda3b22b92fb14e5a17ebba5e9d614be44f0ae9fba0f9dac2ec4549742ddf56')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, 'ab428bb89e3d9d19d391f0395fb3248509c253f1a763da7d0bab51cddbf9bb7d'), (14312, '60f6ec81ed5ad35719a44a090915e011c977ac7300ce913a6ff007c6cb48aa8c')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, 'ab428bb89e3d9d19d391f0395fb3248509c253f1a763da7d0bab51cddbf9bb7d'), (14312, '60f6ec81ed5ad35719a44a090915e011c977ac7300ce913a6ff007c6cb48aa8c')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((24230, '0053fd965893c00d3d889c035a9ea192cfb40e8936d6f3f8a1c47353a4fca982'), (25994, 'da2b80c976bd5b2294ce0e0b403265985fd9bc281e2872bce4a9d7362f7ab414')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((50733, 'eaafbea419db734b55f2ee4e7b4466b33b6d3e69824b05b8e42b488ca1b231d3'), (53673, '411f5e3c9591d1a6cc900f900c695ea46ae9591b8a10ef723d960629a141acd9')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_expression_v1.m': ((13861, '2381d439fc434277bca02fcb3aa1b76ff02dd49aaa66c7d1d959f44cbe8703c5'), (15324, 'cb9e2c2270d862cd2b5f032d5f5f18ecdc0aaf8d79904b7ece45c46c7f3cfcd1')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_v1.m': ((158610, '3b90280ba2ae45295b7e78dd323bd521b70cca213731959b08f9a6faf188ca15'), (158740, 'dba9ce38937e36c116f19f8519bcad7b8abc5cfaa2d1070f13856ac158b638d5')),
    'plugins/modules/math.numeric/api/operations_v1.tsv': ((61389, 'b4656aa7c093d2fc74e717c4699c9a8bad1704daa2b412f4164d92a6c5722807'), (61760, 'e6423415ed46a8f99c655be01edc6cf928ab04bbd76a6cf9d8783669653b16aa')),
    'plugins/modules/math.numeric/api/script_bridge_binding.py': ((103568, '2277516510e42b3c4cfee02815e0e202551168d0d2b7f49300b0d613fe99606c'), (104512, 'e67aa0add06137af81e3ef9fb5e9a63ef2079aaba5099b2be53ce80bbdd0920d')),
    'plugins/modules/viewer.mathematics_explorer/module.ini': ((22516, 'b018d2487551afd3e5d21513341003d0c4c6b9fe6e4565a876056d644a1177d3'), (23286, '8d43fb7992d1c7c1966118224b65fa40f126a79f36474d9221a6b732c761317c')),
}
PRE_MIXED_POINTWISE_CATALOG = '29b7fe99a6005f6145134a09dff596d6dd3c91ab14f1487ca123becaa0398a63'
PRE_MIXED_POINTWISE_MANIFESTS = {
    'function.accepted_polynomial_v1': '5c66546d5a63d6d71a800287c054ecffa3f95101a4cbf5f5f680aa88d51a6e4d',
    'function.finite_sum_v1': '4779e050d68898f00092150997816dc3d697be58c23edeaad6526f963e187587',
    'function.fourier_partial_sum_v1': '0ef73202a37e4f45313942ae65f429769030c98232627a45411ed1df85a66d94',
    'function.functional_series_v1': '70310ea19300df2170da0f380b1328e2972b5b3e0699e3057da8cf251cd6bcfc',
    'function.koren_static_6bx7_v1': '91358c34519f5f7d646601845c2def3bc416caa9d3916ab9b74cabea1c4e7a7d',
    'function.laplace_rectangular_pulse_v1': '5d5b2c805fd21aa5d3df502b01f36c14575dd948358cc1a32035c0cd93bda40e',
    'function.physical_surface_v1': 'd7b3ce595e28717de69eaf65f0061bf1ea407da513d74ba6d21dbd051c0b1b0c',
    'function.piecewise_real_v1': '61b9d30171cf20c48a2d6a868719dc66bf1479fa979a19c57911a1e244f66948',
    'function.quantity_real_ast_v1': '9c67eb0f2046de70bc7478eeb581cc7f0fc4a9283b2cee4db0ab47890beca03d',
    'function.scalar_real_ast_v1': 'a2618945de8e2f1f97aca8086722b723a8a8adf16cab575250c35ebd3e12b362',
    'function.variational_quadratic_v1': '65e6ef61f82f5720fbd2c5338dbd06a45ce4c9fa4dfadcc317f840639de5d377',
    'polynomial.scaled_binary64_v1': 'dbfda1094b02143fe2835f419a9b34b9ceaec807f0c1b49161bccdb159b90051',
}
PRE_MIXED_POINTWISE_SELECTOR = (346322, 'ca182e0e940358fb959818ca094b33b2a2fe638f594d92ace6ba57c37ad2b0af')
MIXED_POINTWISE_TRANSITIONS = {
    'core/python/gxtxt_accepted_polynomial_host_v1.py': ((10598, '6a87266f527261db711a0ac130a2d7e98fa59ae5b5e88cfaddaf6a7b2d30a421'), (10653, 'a98274477a2044af929d27ee501a497fe7728b3d76c411213c874a2bc3319c65')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((10701, '74ad46a8d5ef965c0595930c512b0203953f0c9fc5ff55a9654b6c1116a324f3'), (11253, 'bf54178adc7cb89ea7cb33890e97c479029c42b2c911e3df5ca2b73902fd0d3a')),
    'core/python/gxtxt_function_execution_v1.py': ((34057, '57441225e783b25aee56e4237513c304b6863fd247eaf62c81af2a740395e31c'), (34333, '83e67ed11457e6b5691445b1277e26cffa8aa75747291c5f91b300af5fcf2ca9')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((12610, '90dcea0385192f362aec2a964164e2b86490438af2a49550ba3fb4c56c603c66'), (12877, '1617647b8881e2d694fb00e3f9843122ea13b035ff7db5ef414eb71bd4f4997a')),
    'core/python/gxtxt_function_object_host_v1.py': ((35688, '0b58d3a02de82e04011134fcde8ec5b2b79f22f68092524acb897709bc953e21'), (36818, '94826f7965afc3476e57722229245676797185127f7faf89b9db5f2a263cded0')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((18549, 'cb72a107b32a7d1ba82b6a33fa03bc11c59ce0d449574dcd40c7f1b4590737cc'), (23191, 'dafbac37a9b2db6562a02df87f5d1d8084c602b5c8c6da3c8f434bef947cd5d5')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((32418, 'b0769b78d056b890c553be230307b6915b4a082cc3cedf4dcf2f43c211f8631b'), (32515, '4ebd878c10af85c5636b024b3dafb44b2e59e74954e9fed8c6f75ae9aab2d0ba')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((38257, 'fe276f20517e872cfd0a31962971c9a7d8503189d539d47fed816ba81168c015'), (38142, 'f4b50e2ce13baa942264377a906176a7eda525b61c32baa9d76499750c65a0bf')),
    'core/tcl/mathematical_canvas_v1.tcl': ((40481, 'd6ef9c60a3c147d1fe37b545929585a8bdf1adb48d44bf08a95996cd5721e4fd'), (41175, '49a27bb629b945db7631c95d3ba8f7dfa9b924a419d46fd03cabd490163b7427')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((674463, 'd8c90e3db3c5ced17957f6a8ad1814c51d85119eb5980abc49a8e98734b23011'), (718598, '86dd47d25c5e7d078439ab8114488224f0a51a8bc62725e90e947ed75876926c')),
    'core/tcl/mathematical_worker_v1.tcl': ((43040, 'ecda3b22b92fb14e5a17ebba5e9d614be44f0ae9fba0f9dac2ec4549742ddf56'), (43217, 'ab76f12e8ed4abe356f7e08052741dcfad8a08e5b473b8a4bb0befcd3e19aa89')),
}
PRE_QUANTITY_SAMPLING_CATALOG = 'b09547e6055590b85cb9d197b1a860623d6b210c34bf82779c695359b1a89d5c'
PRE_QUANTITY_SAMPLING_MANIFESTS = {
    'function.accepted_polynomial_v1': 'abf8267e100b26438af1e7159811b90d5bb32b9a48c4574a6e7daf4fe5088670',
    'function.finite_sum_v1': 'cd1397b3ab08a9221668358ff056c5739ef5aef9431365ca0f18969ac08ba0b5',
    'function.fourier_partial_sum_v1': '5257ab47ae9b1543f0d696de8b59761d800c0294e6a2381177d3e3e3a20f474e',
    'function.functional_series_v1': 'cc01d1bfd6dcd2b1e427bb5fd4b4875708651add502c19d00367854d431ae6fd',
    'function.koren_static_6bx7_v1': '0884c751ee40fbb59068e2f4a170777981bd1444ed97ec9ced79c3abc0f5821e',
    'function.laplace_rectangular_pulse_v1': '0cd666497328947bb2109ec3e01ddf6760eb46857557b381ee304e45cd4efaf7',
    'function.physical_surface_v1': '2b95a79c62772eeea604e6df4b9b766106dfd38e43b3cb3b30aeac9347ebfd59',
    'function.piecewise_real_v1': '17f587dea66cb4112451247a15ac5cb4b6e07b3f41bae07bcd2d12e38afcb109',
    'function.quantity_pointwise_sum_v1': '3773286903c80752db46e637f68f68682049a5121d304e74dd8a8c46fadef318',
    'function.quantity_real_ast_v1': 'f2843a56cbefe27b5a6ce3e4f490a6c2a9c60594a4c4ba443cd43fa6885fb762',
    'function.scalar_real_ast_v1': '9f54aab6c3c3fe7ba760eba1a4e4b583b9076678198ff72fb71c773b5e00d944',
    'function.variational_quadratic_v1': '8571352de9caf8868ec542c1ed3cf13b10a66b4a61bb5451e6570f78d0d7ea18',
    'polynomial.scaled_binary64_v1': 'dff9690bc7679fa33e618bad6401cf58dadae6a8f3fc0b379456dd16456f7cf8',
}
PRE_QUANTITY_SAMPLING_SELECTOR = (350665, '1d6629d0a6568f9cca840db97385dee1cbc60f256b2b715a41c8f55996cf44f7')
QUANTITY_SAMPLING_TRANSITIONS = {
    'core/python/gxtxt_algebra_samples_v1.py': ((5656, '370ce69df0d7de2e1c37ee97c590299607718052d769bc82168b9a9c178d2ffd'), (7760, '2bee23e77b9fd61cc4702cd2279ba02daf56c5d57249c2e6dafafe9f741b1568')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((11253, 'bf54178adc7cb89ea7cb33890e97c479029c42b2c911e3df5ca2b73902fd0d3a'), (12203, '73a8abc70802186bbca2db10d58d18949b39f72a70f5dd29467b17a8d125ec0f')),
    'core/python/gxtxt_function_execution_v1.py': ((34333, '83e67ed11457e6b5691445b1277e26cffa8aa75747291c5f91b300af5fcf2ca9'), (35037, 'ed0ca99386595379f85100f97f2a71044ba7f9f36d49df65a5c48af39555cad6')),
    'core/python/gxtxt_function_object_host_v1.py': ((36818, '94826f7965afc3476e57722229245676797185127f7faf89b9db5f2a263cded0'), (37019, 'f4a25c11ef7add39b5d3a7e8bd86dfd9bf4994fc47d9533fdb5d061bd5190a42')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((23191, 'dafbac37a9b2db6562a02df87f5d1d8084c602b5c8c6da3c8f434bef947cd5d5'), (23224, 'd0697bd23c4ca3a7a7e0ba89ee4b82c7014fac9b5e8d5696a976a12bc930f725')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((32515, '4ebd878c10af85c5636b024b3dafb44b2e59e74954e9fed8c6f75ae9aab2d0ba'), (32617, '1b305d63da84c308af5cc7e218ae30da8cfbdcc4dbf2708d86d1daae2e92331f')),
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': ((19360, '483e69390bc0c01bc1347f498367d05b62eb147662d4ffeb2728cb004aca78df'), (22627, 'c0e2f792c45ebcfa71c6684c3b1cf4d6e81f75a2024bd6f1a2d01b85724ee28e')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((718598, '86dd47d25c5e7d078439ab8114488224f0a51a8bc62725e90e947ed75876926c'), (763617, '409e01e18f8e6df1bb66515f57e48baafb1d823c9f82cd7ea56fb1467d05aa70')),
    'core/tcl/mathematical_worker_v1.tcl': ((43217, 'ab76f12e8ed4abe356f7e08052741dcfad8a08e5b473b8a4bb0befcd3e19aa89'), (43414, 'fa64985e9cbcb5f900baec19651cd47af5e4ee723e03bec5241e3a7157b50eaa')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9194, '0c5b7b3af1c510d279ac0aabf57596f8ae2bf7d36e7a5137512333fbf8c6983b'), (9295, '2a0e837ba9340d50b4232e8918277ec37faa77da04441eea46a37476fd4e6772')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9194, '0c5b7b3af1c510d279ac0aabf57596f8ae2bf7d36e7a5137512333fbf8c6983b'), (9295, '2a0e837ba9340d50b4232e8918277ec37faa77da04441eea46a37476fd4e6772')),
    'plugins/modules/viewer.mathematics_explorer/api/function_declaration_recipe.py': ((10818, '4f3f446df9b160008baf17a8feb19b7788a8c2176f2a859943e266bcd3b4f493'), (11183, '7ee5946175f77672703f7a817f437f1a0da97ef676ed6391ec765b2fd373675b')),
}
PRE_POINTWISE_EVALUATION_CATALOG = '0893c376df6b6ceb263b200af51f7cbdcc07cf24f3a15665bc0e0a8229daffc6'
PRE_POINTWISE_EVALUATION_MANIFESTS = {
    'function.accepted_polynomial_v1': '52114796f409621b9625d9f4f4b52ecd3605133b6c161faf31fe10d4388358b4',
    'function.finite_sum_v1': '2a039e9af7cb4a69aa861eabe55ca537c4197eede139cd04aa8c4938d203a3ac',
    'function.fourier_partial_sum_v1': '4cb3d4eff0600a1b032a0fa52d05d9d555a19bb0b0bfe1cf62f9611f6b84930c',
    'function.functional_series_v1': '51dcfb2d4c0b4b3837f9c3a0e41b1c9463abbc1a4fe5bb537941e7d2406edc59',
    'function.koren_static_6bx7_v1': 'd9a7462ec98830ba0bfab9fa93ded2f3233293b8bbd4fe3e47e427f5c5ec716f',
    'function.laplace_rectangular_pulse_v1': '90fc0bda3336ca3732d0efbcf7e5993b077053df8c4c632e5ed35b596f8bf77d',
    'function.physical_surface_v1': '086f8579cb356c9813cebecc1ee05f8a9a63a229cd8facb1b8f7f49dd20ddfbb',
    'function.piecewise_real_v1': '01148197cc12827335f50ad9bfc85d63e25991e95a0ea2edbb370b93fe96c979',
    'function.quantity_pointwise_sum_v1': '4685e75678faf0b34ad1bb557fe2d3426cbacd8a5e6a7f4b09b5e8fe2578cce1',
    'function.quantity_real_ast_v1': 'd8e9d033420df80e52f2772edc8bb63e4631fc79592d6cc46940aa5f36a29046',
    'function.scalar_real_ast_v1': '1ece1556df18626fe3e79b17e0e3726e62b8e4c1dbba4d37abcbeed55cc89297',
    'function.variational_quadratic_v1': '7671644047222b87a7086222ba0ab543f40b659a8e5ead341c26969034e014aa',
    'polynomial.scaled_binary64_v1': 'ca554b2539cc678dfa8a551964e2abc46effe9ddc1ab4b52e12ec9874b9632a1',
}
PRE_POINTWISE_EVALUATION_SELECTOR = (358043, 'a8785905c4a8cb25aabbbf7126e171b2cbf8eaa54b195a1d47141addfa65971e')
POINTWISE_EVALUATION_TRANSITIONS = {
    'core/mathematics/pointwise_c03_layout_v1.py': ((4083, '01790c7ad6d1e4a35fc0aa49fecd92a1f90c27cff095ccbb1273a7d3223a8f4b'), (7017, '74c180d9e6420d51b6bc033d581f3687a2a20137b08bb4bb7fa33f1a56397ae1')),
    'core/mathematics/pointwise_source_recipe_v1.py': ((4515, '67b43615d5c75cbab2017af3c33d4d0b46728c5f626a50c2da7f17591aafbea2'), (5064, 'fbf7ab041c74960c6bc5d7b5ded5c44dd700cac44637f1d55407fc7376558f5c')),
    'core/mathematics/pointwise_sum_function_v1.py': ((13839, '151fe2fc33f0c304812974cf9e7e0674c61d2ce002b250ff2f0210894c24504f'), (14866, '5420bc290ee5d5ad480bbae6dab45e5367725034d825c2808ff4e44b224b3f6c')),
    'core/python/gxtxt_algebra_samples_v1.py': ((7760, '2bee23e77b9fd61cc4702cd2279ba02daf56c5d57249c2e6dafafe9f741b1568'), (11115, '3bd3214184524d930ab1b88d3043486fbd882646ea181223ce479e0bca233cdd')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((12203, '73a8abc70802186bbca2db10d58d18949b39f72a70f5dd29467b17a8d125ec0f'), (13280, '3482f4889999ad09dc832e8c5826673f69951bf9bbfb06c4834265cfb869487c')),
    'core/python/gxtxt_function_execution_v1.py': ((35037, 'ed0ca99386595379f85100f97f2a71044ba7f9f36d49df65a5c48af39555cad6'), (36331, 'abe4a52be1382e7422828ec181bdafc6e723b1b56dc7cfab753fea0cd174344c')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((12877, '1617647b8881e2d694fb00e3f9843122ea13b035ff7db5ef414eb71bd4f4997a'), (13091, '083fc0e866efc561b17891a628299161ec4acee434b3d64ae034b888ea41bcfa')),
    'core/python/gxtxt_function_object_host_v1.py': ((37019, 'f4a25c11ef7add39b5d3a7e8bd86dfd9bf4994fc47d9533fdb5d061bd5190a42'), (38174, '126069b61ae3ca11959a0d74805fd06a7075c6cbf84d0854f42cc5d0e2a3de0f')),
    'core/python/gxtxt_quantity_expression_evaluation_v1.py': ((5394, 'f7c441fbd429e02cd64af39c0d0c2d881a0ac4bcae0e776d2d208069aea780dd'), (5396, '918dafae4b39822efcd87b75f5794d8353176d7e79f6485ed62b59c320df6b6e')),
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': ((22627, 'c0e2f792c45ebcfa71c6684c3b1cf4d6e81f75a2024bd6f1a2d01b85724ee28e'), (24068, 'c9a9d53b81991fa9405a3e06807d5a52cd369f4cafe9fef396457e6b72094144')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9295, '2a0e837ba9340d50b4232e8918277ec37faa77da04441eea46a37476fd4e6772'), (9295, 'dcd73ead60a64dd1071fc3ffa2786c6475b3b164afe75fe7c378f1056b945719')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9295, '2a0e837ba9340d50b4232e8918277ec37faa77da04441eea46a37476fd4e6772'), (9295, 'dcd73ead60a64dd1071fc3ffa2786c6475b3b164afe75fe7c378f1056b945719')),
}
PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG = 'a4b6454e93adb8cd25cdbdec23c79539f6c589ccf662ed362c9ed0cd5e042431'
PRE_PHYSICAL_FUNCTION_GRAPHS_MANIFESTS = {
    'function.accepted_polynomial_v1': '83fe3b0e10d3ceda6c63867ebef7bd1277e3ba1e406f724e6f9833659e5a0ed6',
    'function.finite_sum_v1': 'ecfcb1acd00f3166a9f93a25f5bcc7fa9f78f08d520957a832794610ec0b4ed1',
    'function.fourier_partial_sum_v1': '9a3ffeefc53c64138afe213be6d21a69d27892beb3bd410389345591dabf5ded',
    'function.functional_series_v1': '51ee5e847be6f242ff4e96b12263dc39fbc2c9fa730c6963387b6ebf8f7d27a8',
    'function.koren_static_6bx7_v1': 'a668a451e706c0393b1d3165934992f7750e31fe9345d66155298e69bf9e0875',
    'function.laplace_rectangular_pulse_v1': '8eaaaa92cab2be68468aa5e1143c9538bd120f6797d7a55409b022301469f62e',
    'function.physical_surface_v1': '438e11c2b97fd452a296c5ccbdbfbe937cecb37af1c805d825d43550fe334268',
    'function.piecewise_real_v1': 'd7266222b24851acb98f6d84f9586ba0488c7a3044d505d349171dce2ed55750',
    'function.quantity_pointwise_sum_v1': '0f068d974c9d633900981124277b7b4b03522e2d83947e9f6bc370b40edc7f87',
    'function.quantity_real_ast_v1': '7671ff343c4074e1d5170986d7add59f09d8de0c6f47a3be24d3c1578935844a',
    'function.scalar_real_ast_v1': 'b75baace9608bbb4b3c0f8f5fb63bbd13b4c864ea3029169dc1280c9be536690',
    'function.variational_quadratic_v1': 'b644cac012c811ace000de77728da1d3983ff2e2697b958cb7feaad71e62e2a7',
    'polynomial.scaled_binary64_v1': 'ba7062d36933a90ec929c39b2aa3eadf1e255e4a788be72782e537d791570566',
}
PRE_PHYSICAL_FUNCTION_GRAPHS_SELECTOR = (367619, '946a0be8934fc81258c1edcf91a4601878b4101d120d21426842cb68b1a0d66d')
PHYSICAL_FUNCTION_GRAPHS_TRANSITIONS = {
    'core/python/gxtxt_pointwise_evaluation_v1.py': ((9683, 'c627a93e253999c584243a118a7faf3a6ee65d951bfc2ce4a6a70f1da0a369e8'), (9679, '82897eb0279a87b70a5f8cdd54f587820b1f1310a756139aee3edf54186300f1')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9295, 'dcd73ead60a64dd1071fc3ffa2786c6475b3b164afe75fe7c378f1056b945719'), (9599, '0d3e19c3b93e981d5fb8f0d497724dbccb1f9b630cf87e4ff1fedbe04bb00624')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9295, 'dcd73ead60a64dd1071fc3ffa2786c6475b3b164afe75fe7c378f1056b945719'), (9599, '0d3e19c3b93e981d5fb8f0d497724dbccb1f9b630cf87e4ff1fedbe04bb00624')),
    'plugins/modules/viewer.mathematics_explorer/api/mathematics_explorer_api_v1.tcl': ((4794, '70e909525c6ed1e546eb3889a69ea8775b506451582e51844f6705faf3574ce4'), (5799, '5706107dcbf51775911007faac1260ddd5fba61d356ccae29bbc03699469c077')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((49459, '38d4547f6ea3921e2a04921b02320937785cacb5dedbfcf3f7be0bd9bc5ee3eb'), (51686, '683985342a58f3c1c8928e06cd8a79e448a15eee311cc9998ee2f0cf3cdc8068')),
}
PRE_PYTHON_MASKED_COORDINATES_CATALOG = 'bfea35373841078975a71932b9c029ff5e804d0e669dfdcdaba170f370b075a1'
PRE_PYTHON_MASKED_COORDINATES_MANIFESTS = {
    'function.accepted_polynomial_v1': '98e55bb694a9e85ec1fcc2c1bb9db0070634dfd61ae67f1521f27a7526b01db8',
    'function.finite_sum_v1': '40df5cb00db18f384862594647d01133b2378e6913f7eb846043448f4931702c',
    'function.fourier_partial_sum_v1': '0eb27c39b02138ae8e83902a357a83de8bfbf26135d1a0fff125a76d4d13d46b',
    'function.functional_series_v1': 'fb76d3ff217383d393445c584e6ff40b0c3f93815889b715fb031b4dd822588e',
    'function.koren_static_6bx7_v1': '3562f3246a7b7965d58930c87f676b49b30f0e31ffafabaf6585080dc7524d84',
    'function.laplace_rectangular_pulse_v1': '20167455d5e410eb747e34901bc9bb5e0e3557f95df9baf8034142fea3c2b92f',
    'function.physical_surface_v1': '95b4e4bd333799ff44fb5da6ae722f9495535294bab3168b1fe313e4681f6b53',
    'function.piecewise_real_v1': 'c18655f970632f1dcad177b989692d520507e2ce94a89b6d2cd4d42accb5b001',
    'function.quantity_pointwise_sum_v1': 'e6906457e6a772bd99205aefec3dd85ba745f41975580f2794139b3dabc0604c',
    'function.quantity_real_ast_v1': 'e41b770e7c31ae346dc9942d978781a02f2dafadcaca9914c01d9f6a2438e6c3',
    'function.scalar_real_ast_v1': 'd28ca02a416f97996dfa211a7cff90053df62df0d2903f51f00f1bcab91b48a2',
    'function.variational_quadratic_v1': 'bafc7d20d08cd58978601885f4a1135ca2331451d442e5a1c08b47c1e13508a1',
    'polynomial.scaled_binary64_v1': '0f30a2182a49012e4598204cfb1b5a76e1138b21a8e58ba4d43103ba131e2f40',
}
PRE_PYTHON_MASKED_COORDINATES_SELECTOR = (371441, '93a2da3d51bc6ae660796370a047918f1079a0b713fe532a225caacb8cb03991')
PYTHON_MASKED_COORDINATES_TRANSITIONS = {
    'core/python/gxtxt/__init__.py': ((18526, '72aec5b69056dc96085dd7e605f13f6e7963750b54ada184ebc0387dbadc52c6'), (19141, '97f6075e6bf000e1800a6c4de040031cddb0c83acfe4615190f567e12ecd258b')),
}
PRE_SCALE5000_PREVIEW_HANDLE_CATALOG = 'cdc1a5f1d6d5acb5d9c9e677761b6405bb2dd7d2c985dd2f4e86afb313b137c6'
PRE_SCALE5000_PREVIEW_HANDLE_MANIFESTS = {
    'function.accepted_polynomial_v1': '7cd4511618ee5df6208f65121743e905ac6afd0426fd1049edb7958f3c6d8461',
    'function.finite_sum_v1': 'f7a67ddc864c1ad2310fa2ee7526a3cabb0fa90f5bd7bc7d321b48808180aa4b',
    'function.fourier_partial_sum_v1': '53f4bf9a096ad04dfbdec7263a3494076ad68064ec8d4252da84bdc405c330f7',
    'function.functional_series_v1': 'b257b987ce858a259bce13ab13e612bc322cd59a7cb4f32e8db0a373679d28ac',
    'function.koren_static_6bx7_v1': '6da98e0ca7a57efe196667723b794e5dff906b91de2848d84b2b7e684f07f49b',
    'function.laplace_rectangular_pulse_v1': '5d4b426b569ec60ebaa8c135534482525053657b4a56a11e275cfa2030ba6c00',
    'function.physical_surface_v1': 'e45e4c5a04a8c196926389194a1916e8db557247087805f5662a1dbc9200f6a7',
    'function.piecewise_real_v1': '37155a0621350dd7b97a23d90fc75f7f47c1f4ebdfe28d8a8c8812fde743e8bf',
    'function.quantity_pointwise_sum_v1': '89cbe42548417fe6ea0d4846a3027230bb878412a39dddc5073dad90c24c831b',
    'function.quantity_real_ast_v1': 'bf038b2c15922ec74f13ed819e6c80c86ebc2871446055f4c554d6a1462ce62b',
    'function.scalar_real_ast_v1': '7e68221ad8b5fce664e5eed26085c7534af2966d761f2c0118c1349e4f3f21ec',
    'function.variational_quadratic_v1': 'c16207a5fd93404264384f09da83c205c6c42a449f1d22a6845f30abf526cc4e',
    'polynomial.scaled_binary64_v1': 'a411c8995e8d97c76d459fb83f851ddc962d524af466e201a799eff37bd66f3f',
}
PRE_SCALE5000_PREVIEW_HANDLE_SELECTOR = (373954, 'd332f171704df8ac20cac234a7df1932e96a5d3841d5dfa9e5da6f91816e444c')
SCALE5000_PREVIEW_HANDLE_TRANSITIONS = {
    'core/tcl/curve_source_api_v1.script_bridge_policy.json': ((9745, 'eb90ac82d0946fe4f44f1195ef9111a170129b8b1a8049f8a5fdbd47501b8418'), (10521, '12c4dc559f5a1f641d963db93268d42259360f7ac89392f5e4131d5b208c3cc6')),
    'core/tcl/dataset_preview_paging_v1.tcl': ((18761, '8861f7b390589d36a36911c7edc527ccdc5cf99b5e40fe62c521c41129d14675'), (18968, 'dd5b3b895a191a7151b30927b5a08ae2e0fbbbe1d343e39838ce76870765fc11')),
    'core/tcl/table_stream_api_v3.tcl': ((21258, 'f204ce1de8e40c0773688cbf5960de77adb7c8c56004af8ab5b73529f50947be'), (22025, '636efef5f939fc17457b1c882eb930cda571c70e0baf5ebe7ba3d50ff14546a6')),
}
PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG = '18493072d0fbb8d2d9f70dd2320121d9d95b84f40f8bc2b0940c85719226723c'
PRE_ALGEBRA_SAMPLE_LAYOUT_MANIFESTS = {
    'function.accepted_polynomial_v1': '39e9bc48de07a47b47c3ef50282ba572c5e3e1baddba1692ced70ef5dbaa36bc',
    'function.finite_sum_v1': 'a432c996ffe1bc6261c4cbb98146cf62e466f139410473a60350b273c27d148b',
    'function.fourier_partial_sum_v1': '3fee6b899bba5ada0d32b7a3e53af4d7d826d59f97f67c889cc02c5783a0adaf',
    'function.functional_series_v1': 'fd2e9541ac208b52fde374eee9d86b3783c112e8d68768e2856d91143182d8b6',
    'function.koren_static_6bx7_v1': '4641ce518137cfa8b0d1720d9a7bd30ee01d545d334503cb18cf7397bdb4f99a',
    'function.laplace_rectangular_pulse_v1': 'f22dfa7aa3f0f98b67250eded975346d7cdb31e455ffe9e691f66cfca7b28e63',
    'function.physical_surface_v1': 'f9d95dafe1bbd4b52bf80cacc1dcf679d6e6adfc69841683667897a3c783f8e8',
    'function.piecewise_real_v1': '8c93dca883d7d8f42bad9bb660ad426bf2bec92f25d6d2db586b933800929c53',
    'function.quantity_pointwise_sum_v1': '5762248fc6c81d8ecd3a0a13d956a64f8701882802aaf3fde6e2952bd7107cda',
    'function.quantity_real_ast_v1': 'a9169a4a245f85799526fd61c65026e9e77ae7ac48c62b3f22d1997771d52aa5',
    'function.scalar_real_ast_v1': 'af49e8a032ddafe9ecb627f05c88b263d804e71665dabc7f90879dc44ab1f440',
    'function.variational_quadratic_v1': 'b3409bf30bed25b26c4096c0548994db7e09617967b06efc1750fe4c92ce4a54',
    'polynomial.scaled_binary64_v1': '2dbf8b6c1c4921e421308cd0de50656d5a5b84cfc700870186ccc9266d4902fe',
}
PRE_ALGEBRA_SAMPLE_LAYOUT_SELECTOR = (376868, 'f0e846675f2ac06a99b6565dcd9d6ee9692c7a7677a243054f74749eb137d9e1')
ALGEBRA_SAMPLE_LAYOUT_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '0d3e19c3b93e981d5fb8f0d497724dbccb1f9b630cf87e4ff1fedbe04bb00624'), (9599, 'dc3f6e6faa9687b674e673b905e62599cbd10a26ca6394d34d3b1dce617dd685')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '0d3e19c3b93e981d5fb8f0d497724dbccb1f9b630cf87e4ff1fedbe04bb00624'), (9599, 'dc3f6e6faa9687b674e673b905e62599cbd10a26ca6394d34d3b1dce617dd685')),
}
PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG = '13e72a5ab5041e8b59c70cf051f00265073d36883f15bb471fa2e8977b19c277'
PRE_ELECTRONICS_QUANTITY_UNITS_MANIFESTS = {
    'function.accepted_polynomial_v1': 'd52564c4ec741cbf5b0c685ba7a0a003fe7eed6dc09e735957d184dc076545b9',
    'function.finite_sum_v1': '59454504b95eecbda187049d88663caabfc95023fce100cceea94ddbf08c9874',
    'function.fourier_partial_sum_v1': '752208587d5e008c83fea9a46172c25a8003e8fee58a6d0673513c9a29410dd2',
    'function.functional_series_v1': 'b6934a9e6fcbd2ce3de5684346ee9533ef477531c475e83c4ee80bcc56b7cf22',
    'function.koren_static_6bx7_v1': '08ffc1fb99ac7532836b43ce5e790a5651e36390b772bd5f489c6cae772a7931',
    'function.laplace_rectangular_pulse_v1': 'ba947b7e4d3ba9b854c6d27afc79039b55d2e25118f9153d6ecbef3beba5f219',
    'function.physical_surface_v1': '129fbde25b8a00de03882c1b0e04ef092e3699b135c795925b4f0f8dc86c470c',
    'function.piecewise_real_v1': '194cba8aeb5349d833f28fbbcddbac7f394403f53d8129c73bcea32d8f2e6f90',
    'function.quantity_pointwise_sum_v1': '68b5531594d6bf1e693382e1caf8ff5aafc9eda0429266588203f8caa229ac06',
    'function.quantity_real_ast_v1': '3a7d601aa57f36d1e4683c8ae8a4e3d408ed0d7d0bd846392ad64b1c4c77afa1',
    'function.scalar_real_ast_v1': 'cec262abc9134e3875673e980b183bb1abd290ed409310bf48482d6a27f60f29',
    'function.variational_quadratic_v1': 'f2d1c224d9b9067a64b1e36dc3d1529725cd65aa92a6f58bbfd9ea89a118c646',
    'polynomial.scaled_binary64_v1': '8404ba2e2c74c1ab56f74d6630689185071be13a23b0ba175e2965594e516c68',
}
PRE_ELECTRONICS_QUANTITY_UNITS_SELECTOR = (379521, '2f1bfb4a26ee65a30cffa799a849fed29769d57fa11593d4a1466346ece6c3b5')
ELECTRONICS_QUANTITY_UNITS_TRANSITIONS = {
    'core/mathematics/quantity_expression_samples_v1.py': ((8159, 'a97879b00843156387782499bf5bbd9b5c93dd3a468bf7d4b0d44b45b0228bbe'), (8655, 'b7e07df31818c986447adc5c0d9ba46077abd9848f86a3fee4825d52d9f58570')),
    'core/mathematics/quantity_real_ast_function_v1.py': ((17805, 'bc0718e93401bf797508617c7c9150f62c256c4d7def823238bb73a400c47d90'), (28809, 'b8aa8241aef90e669ac1872ef1b68a12270e059100073d35659bf2b12fb6244c')),
    'core/python/gxtxt_finite_function_evaluation_v1.py': ((23943, 'e58b4de1bf8e0a7c449385cf0d8c19e2669f0fa65c4eef644f0f3f6e26c9d021'), (24047, '360657b7d95a93ce235ba7b69a9f7a2d3af9d7ca6d1eebb4e33c1e78cb0970c2')),
    'core/python/gxtxt_function_execution_v1.py': ((36331, 'abe4a52be1382e7422828ec181bdafc6e723b1b56dc7cfab753fea0cd174344c'), (36477, '6559a0f4d704d26b2502ebaeca0144b0bec2a82c6a212d577da41d0ccc187465')),
    'core/python/gxtxt_pointwise_evaluation_v1.py': ((9679, '82897eb0279a87b70a5f8cdd54f587820b1f1310a756139aee3edf54186300f1'), (9874, '6ee742f63fc6c942120ae82d88a8a133e8bb67aeb4c69dd4e7ee225387b2dd2d')),
    'core/python/gxtxt_quantity_expression_evaluation_v1.py': ((5396, '918dafae4b39822efcd87b75f5794d8353176d7e79f6485ed62b59c320df6b6e'), (5605, '75d9da9b8750642516969f422a35422db57facdc8a40afd03f2ea9ee17b4349a')),
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': ((24068, 'c9a9d53b81991fa9405a3e06807d5a52cd369f4cafe9fef396457e6b72094144'), (26307, '486946056bfdf5aff2cf31028be8b83ad98f86ee6baec27f19018768c9d0ac18')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, 'dc3f6e6faa9687b674e673b905e62599cbd10a26ca6394d34d3b1dce617dd685'), (9599, '72ac6bef4ea07f5a96796858241f0bd353daa9f979468af87be526c32f500fbf')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, 'dc3f6e6faa9687b674e673b905e62599cbd10a26ca6394d34d3b1dce617dd685'), (9599, '72ac6bef4ea07f5a96796858241f0bd353daa9f979468af87be526c32f500fbf')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((51686, '683985342a58f3c1c8928e06cd8a79e448a15eee311cc9998ee2f0cf3cdc8068'), (51686, '467da9d0cc9151b523e7a1a254fda86a5f1a89a4d4a5590993e206c0163a52ea')),
}
PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG = '1ea27c134ae73395ec664b8b11f23671d12fa7fa06a4ee2bb14816013d652610'
PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_MANIFESTS = {
    'function.accepted_polynomial_v1': '4449fd2f9140938d87a83e4267095bc409c005936823af25dea0e3bc696f83e8',
    'function.finite_sum_v1': '3389c650c728ff3ff589ce84dd58340dcaaa943171167741073500d64710aa1a',
    'function.fourier_partial_sum_v1': 'f3771cf1e80b1c91555bbbfd35a71a3605ccd31b577ab587e689846fd2c6a22d',
    'function.functional_series_v1': 'c06728f1461df244cf8612c1b5975b13fd6b7d6e92d30acc0a86f4ed844246ea',
    'function.koren_static_6bx7_v1': '0ade2b1ca5acc9340488e7a008cb190285234aa06e79528d2cd633adb377c694',
    'function.laplace_rectangular_pulse_v1': '37da084bf1f313f5f5fb85320f0dbd4c36435d6558a919ba52bd037aafba3f6f',
    'function.physical_surface_v1': '3ade624418f86ecec3c8740af90c11b54aefe0953a4728fea967c746855fbea5',
    'function.piecewise_real_v1': '7299184684966bdab3da4ef7369e48a7fc58fd814d4cc5d3666aa21c27de7be3',
    'function.quantity_pointwise_sum_v1': '55e1732b816c73052a1c82c2c05382fbc43bc3a81abfe4a81f1af499f67abd60',
    'function.quantity_real_ast_v1': 'c00e8f306e32b7947958c39b1bffe42f3f84b493b0dffec54afe1ffa647bcc08',
    'function.scalar_real_ast_v1': 'db968fbd90ee6aefb75d0cb10e762b393b12eabe583ebcecaaf11173967ad4aa',
    'function.variational_quadratic_v1': 'c642f3465e0ca920fcd02214f668d9484755c5fe5d3f5488ea279b4fb05e69a5',
    'polynomial.scaled_binary64_v1': '34c695ca8b14b7f3dc0056fb76b477137be876cab8abe7156c06935dbc6128a6',
}
PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_SELECTOR = (386132, 'fa8fafa1d78f76293651915648c420ef008cdd38b679d2af8879270f9cda0818')
FITTER_NONPOLYNOMIAL_FEEDBACK_TRANSITIONS = {
    'plugins/modules/viewer.dataset_curve_fit/api/curve_fit_function_handoff_v1.tcl': ((15899, '73441fade3c04d4b7569d57d2700508cc35a7bc8ba0245a887fb7ceabc7be7e6'), (16258, 'acadf88ac4e484bdcfea3cc1c75ada58e8c99036c1fa9940293e476946a9348b')),
}
PRE_PYTHON_ARRAY_RANK_CATALOG = '78e4866dff5aed297f54905b7e92d3260078ff6cabd16b76f8736df0dd6c6e0b'
PRE_PYTHON_ARRAY_RANK_MANIFESTS = {
    'function.accepted_polynomial_v1': '7e7136496ddfaeae01e9a9fd24338ceb913e3255fc2d08e137c71efa6ecb8cdd',
    'function.finite_sum_v1': '6ba288958dc493a96d5638cca1867aab2ac323bac6e616ca10538aa20a812cd4',
    'function.fourier_partial_sum_v1': '4cf4a5a8ae1fd5d6f9d23526d42fe4a6f9bc5429e5d387f197017bc9ce8fbb0e',
    'function.functional_series_v1': '553e36e4f3a04ab172b4e805f868a1d29de88b2feecf1ab787717bc680fe10f7',
    'function.koren_static_6bx7_v1': 'b05c62ebd13065b6467c480297c06ef896b0cd04f1f5d25ad804044e6b84f34a',
    'function.laplace_rectangular_pulse_v1': 'a42acf4f90fc9197390d28e230c2ec443e04a030f47f32b5d7a036d807018430',
    'function.physical_surface_v1': 'cc82531deb743675cc741739e91d5819ad98ab77a422e0556533c369edecc04e',
    'function.piecewise_real_v1': '780bcec12e0fd8011b2cce542326d93c2ae95f403438e00ca15234690b8e3312',
    'function.quantity_pointwise_sum_v1': 'e16bb74fc6a55d22a957a4c2ebec38b916e28d20ff0f3b862d27954ca2977aca',
    'function.quantity_real_ast_v1': '0756ea9f52aeba4ab9cdd4bd4a61658af16a2ad102e9768ea5c8380c37f2de00',
    'function.scalar_real_ast_v1': '33147416bb1be813750b975d1c8d2c367ea02d0abfa8fce124fd5a5c49d46ccd',
    'function.variational_quadratic_v1': '92cecaf78cf4db309271832cc26fbd635fcdf54ae33b68cb5cb807bcbcbc3241',
    'polynomial.scaled_binary64_v1': '4147db7bcdbf9d03e5804a95ffdae105c708ef46c10b6c7a537ccf21af44ff39',
}
PRE_PYTHON_ARRAY_RANK_SELECTOR = (388711, 'e6d47a60e0ea15380a3e10f23215be606f43f6592e7e277988ece7f68937d43d')
PYTHON_ARRAY_RANK_TRANSITIONS = {
    'core/python/gxtxt/__init__.py': ((19141, '97f6075e6bf000e1800a6c4de040031cddb0c83acfe4615190f567e12ecd258b'), (19240, 'e09e4d0f58b7338cf8d3fafc5bbcf3d604b899737e0831c97603c0225ada9323')),
    'core/python/gxtxt_scientific_binary_v1.py': ((16491, '6322f1849b5d33163f4f5664dfc15bf349ada126ddc4e2b92ecd07bbe849cfe3'), (16686, '507e05bde54db60d7b920640041a24e2557eb940935bd4a4dd5e4adadbdc9920')),
    'core/python/gxtxt_script_bridge_server.py': ((66417, 'adfd7053f57f746b9179abef3154a9986875a47c05bacfaf228e615a89851e60'), (66997, '5471e57a7add27fe73a20661050b2461dcdefb4fe6fe95ba0a7a12289f9d38cc')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((19360, '8df690f2f307c66715103893c99d048fe0f13410e45e0d6df432bff5996b02a2'), (19977, '44a209e708513fd0b735f31d3f641d4c92384c5781966a6d9f67247ceb02234c')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '60f6ec81ed5ad35719a44a090915e011c977ac7300ce913a6ff007c6cb48aa8c'), (14312, '467b7b389473198a99d40d244427b19fcf883ffefb09b325eebbf975640867bb')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '60f6ec81ed5ad35719a44a090915e011c977ac7300ce913a6ff007c6cb48aa8c'), (14312, '467b7b389473198a99d40d244427b19fcf883ffefb09b325eebbf975640867bb')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((25994, 'da2b80c976bd5b2294ce0e0b403265985fd9bc281e2872bce4a9d7362f7ab414'), (28090, '57d188c7514ed3514cd06fe6b3e8fc661de120c1e13b70282eb8d322979ccbb8')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((53673, '411f5e3c9591d1a6cc900f900c695ea46ae9591b8a10ef723d960629a141acd9'), (58913, '0a505530e137c3a385036132bb3a9032a1ee45cfbad687320ceeb830fa1fe000')),
}
PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG = '11154aac0f7cb87070f36be4a95d8410bcfa5ea6647b4148cde075f6d787f73c'
PRE_FITTER_FUNCTION_READER_GUIDE_MANIFESTS = {
    'function.accepted_polynomial_v1': '3d0d2520415f43fd0a343d5e80627ac861ce58a8ec54467dfc5aa70431cb779d',
    'function.finite_sum_v1': 'e747cdb06e2e4c4a8dd0aa90d957d273054d9334a5602c06a266c90fc722b343',
    'function.fourier_partial_sum_v1': '8f60fee0d9a2a3a9bd34a603defcf2099ed0d212e6748ed88aa588bc8a6e0de4',
    'function.functional_series_v1': 'be6ca275e4edfd06007f4fcdf6d7136348930f25b8226c3bdc1166e252cc8e2d',
    'function.koren_static_6bx7_v1': '26354ba9a02932efa1739dd2521508c7a20c2603b57f09be957ac7ae5f8697d7',
    'function.laplace_rectangular_pulse_v1': 'fd18dfffe3af67b0704462926436a13c9023893c7154711af746b97cf15e8329',
    'function.physical_surface_v1': '8d51803a1cccfee98e609175ae45e1e11bd5eba1b0a16b6090e6361b6a5f0285',
    'function.piecewise_real_v1': '4c0b097baa35c2f357608556d68f286794126d92ac2817976731fb07b1ea251f',
    'function.quantity_pointwise_sum_v1': 'c5c620554e96bf296f60d068339fee94d997b69e032ce143c661c384fda8b485',
    'function.quantity_real_ast_v1': 'ea5b5b98102613beb89e5e1b87d89c52094465ccf22e8678845e0e87e3e8c2d1',
    'function.scalar_real_ast_v1': 'a1828fceebb6b9eaf2e5598deaf030ba10078d9b821d3b937ed62205e4af1e35',
    'function.variational_quadratic_v1': '3187ba17409207834a62e3d341d76a942165051907f5733d61ed29f929b8d7bf',
    'polynomial.scaled_binary64_v1': '74cdfe4f6792a61a4a9fd0ffe12a40e714bbb20c905d69856c681091d65a4126',
}
PRE_FITTER_FUNCTION_READER_GUIDE_SELECTOR = (392606, '08fe729990c0d18b6cc663293e339d308da9c5c04d562c5220ef1e06f6afec67')
FITTER_FUNCTION_READER_GUIDE_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '72ac6bef4ea07f5a96796858241f0bd353daa9f979468af87be526c32f500fbf'), (9599, '84aefcc8d48ff719aaf5c5bbf3e195c3a469183409a776a0548527bb81ad45e2')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '72ac6bef4ea07f5a96796858241f0bd353daa9f979468af87be526c32f500fbf'), (9599, '84aefcc8d48ff719aaf5c5bbf3e195c3a469183409a776a0548527bb81ad45e2')),
}
PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG = '080444dbf564d256ddbd949ed43cbce9c72ca83bebc7007e1c8e4358f012fc86'
PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_MANIFESTS = {
    'function.accepted_polynomial_v1': '1569bc8d39dba7fdf7dd61abba31768b55ea2d527b93a183b6d72131c3634ee4',
    'function.finite_sum_v1': '2c65a2450e4ec3d65a58a1766f156b8072fff19080a29a1acabfa38b5e611c15',
    'function.fourier_partial_sum_v1': '396c1317d3a36b6cc16a9741d7dee2776d294192eddaeacd2923154dc14f7b16',
    'function.functional_series_v1': '907098b0b9292503ae1e94775a481057e835351b6c4cc3214913c65983717225',
    'function.koren_static_6bx7_v1': 'fa13c6e3ea4e453aaca7dbb22dfbdabdfc6ef5d25936283ef6ec27e807437e94',
    'function.laplace_rectangular_pulse_v1': 'bc9e7bff74c2f5f13be9ae8d63d85733dd52f286459d6069a476177072b58cf0',
    'function.physical_surface_v1': '9d72181c779072d5fbd9a633658287b7c5c62991246c3112bb57dc050adcaf4d',
    'function.piecewise_real_v1': '8195f93d9b65d3ce54ed27fc7d9e669c08bc72e60103fb31182e10804d56edae',
    'function.quantity_pointwise_sum_v1': '388618549fa6b14c4bc166b7dc29808ad1c165593218e4af2961723e0b528f03',
    'function.quantity_real_ast_v1': '2d71e0a41f74681ebffd35aac53b837a41f91b8b8cdeaca2bd5f94e948a7d8fb',
    'function.scalar_real_ast_v1': 'e1696ae0e6491534f30a2decd5918cc875eb0499ea2e3b100b3c6922f309326f',
    'function.variational_quadratic_v1': '0d4a8283c474f5d11415d287335c8373955e6b07b989aa826f0952bf6fe5753b',
    'polynomial.scaled_binary64_v1': 'dd868b47a2b65ea61757829f676143d0710e383848fe6987bfc3692ab6948a8d',
}
PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_SELECTOR = (395364, 'ef79b08b9348427c0f407e5f259507dd0a0c4257332cd75b26bc0739b1825037')
RETAINED_POLYNOMIAL_SAMPLED_SLOPES_TRANSITIONS = {
    'core/python/gxtxt_algebra_samples_v1.py': ((11115, '3bd3214184524d930ab1b88d3043486fbd882646ea181223ce479e0bca233cdd'), (12445, 'ac0c4f7eec641b6a4a03f1d7443db21297acaae5c69d1fd65e8e0d87deac9749')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((13280, '3482f4889999ad09dc832e8c5826673f69951bf9bbfb06c4834265cfb869487c'), (14592, 'cdc1cf0e83d8487de5daef045e0233352911a6021c92b3cbe82c8e1cc0298692')),
    'core/python/gxtxt_script_bridge_server.py': ((66997, '5471e57a7add27fe73a20661050b2461dcdefb4fe6fe95ba0a7a12289f9d38cc'), (71135, '68d3ab07db223113192f027b4a14a7f52b24be06b0db4e08859a19fdc1f6ceb1')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((19977, '44a209e708513fd0b735f31d3f641d4c92384c5781966a6d9f67247ceb02234c'), (20665, '6f0049e672f39e04e2585fbf69f3ba5f262557cdc890caacd726a8611be03b50')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '467b7b389473198a99d40d244427b19fcf883ffefb09b325eebbf975640867bb'), (14312, '82eef2ab0a5b7e0a9db9b2dad499637662169843d99d63c4894074d429bcb9a6')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '467b7b389473198a99d40d244427b19fcf883ffefb09b325eebbf975640867bb'), (14312, '82eef2ab0a5b7e0a9db9b2dad499637662169843d99d63c4894074d429bcb9a6')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((28090, '57d188c7514ed3514cd06fe6b3e8fc661de120c1e13b70282eb8d322979ccbb8'), (29460, 'f2eca15fbc6b58ce44b7e2ca82eff14ce8754967de27413da1b4713e2070dc19')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((58913, '0a505530e137c3a385036132bb3a9032a1ee45cfbad687320ceeb830fa1fe000'), (62338, 'e7473d62350143eda331d76af8f1a43ed9053f6fcde3065bd3a3973621b7732b')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '84aefcc8d48ff719aaf5c5bbf3e195c3a469183409a776a0548527bb81ad45e2'), (9599, 'df8958aa9ef4bbf49a6ce162f5794a739a58d2ac088fda8398870b98d2f12511')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '84aefcc8d48ff719aaf5c5bbf3e195c3a469183409a776a0548527bb81ad45e2'), (9599, 'df8958aa9ef4bbf49a6ce162f5794a739a58d2ac088fda8398870b98d2f12511')),
}
PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG = '7d8dd558d812eeb977336081446e073eb0deb8a9175c891ab89c99d798881dae'
PRE_RETAINED_POLYNOMIAL_TANGENTS_MANIFESTS = {
    'function.accepted_polynomial_v1': '949e8397e55cd941ded0b7c90cbec83574aa73a74003d122e0a8f10cd864b772',
    'function.finite_sum_v1': '801aff79457816cad3946c7eaf944e2021f0348a9c8b15c5c9002c08801d9560',
    'function.fourier_partial_sum_v1': 'dd1013615432bc7ba12e1ae7042ca9539c7c1726e719c7a7653d482910ddf625',
    'function.functional_series_v1': 'b4aa2565f9084351d70639234b6d8d447f8bc1efbfe9cf84418fc6e4988aa28b',
    'function.koren_static_6bx7_v1': 'ef8f6c1ebb8ec5d336d3892cf074731aef90d7d6600b8175294c4905fee640a7',
    'function.laplace_rectangular_pulse_v1': '8637a40afbd8f20987df9f466512549e1dc818bbd3ba64d8521d4ceb1452df5e',
    'function.physical_surface_v1': '543b75bbbe796f5aa1d9e20c758d07ee82215c91aa46b27a281c2534523d1866',
    'function.piecewise_real_v1': '13c1b188623eaa681094ec018a0bdb6475c407cc2287de75ea3d6b0b8568f28e',
    'function.quantity_pointwise_sum_v1': '6464002030466eea4e4e4f8403a3005671f4577c41f8d33cf859783a0b7e2929',
    'function.quantity_real_ast_v1': '648f1b0ec7b471ad46e263407e117d0dac11c205d2a7abced2ab9b18b01686d2',
    'function.scalar_real_ast_v1': '0f99e8b4c2d625be95c1d3812133b4edb3dc92df7d8db4234ec4a3591fcdca4c',
    'function.variational_quadratic_v1': '50095cf458cca7f943d01ca80a636aa01b63f3641d30cb4ba95ac32c9ed03db0',
    'polynomial.scaled_binary64_v1': '96b8793aaa77df607764d3b684f7cb58c1b6940d3765e3dfd5dd88f685d93825',
}
PRE_RETAINED_POLYNOMIAL_TANGENTS_SELECTOR = (399973, '5e59cf06c6a83569da4a14b8b3ca5dad9f4b4cfa53bf18480c07341c937b0158')
RETAINED_POLYNOMIAL_TANGENTS_TRANSITIONS = {
    'core/python/gxtxt_accepted_polynomial_evaluation_v1.py': ((8140, '12963c205391629629372a96cbaab706ee30c2ac1135aa124a61d608d0d5d54b'), (9847, '0f4a48db2d50e936215c94040918114a1e3d92f59f382478fa38da77982b40e8')),
    'core/python/gxtxt_algebra_samples_v1.py': ((12445, 'ac0c4f7eec641b6a4a03f1d7443db21297acaae5c69d1fd65e8e0d87deac9749'), (13112, '5784c62a68595d404dd8e73fbb438409ae9e70daba9a7a102e79ea49ceaad224')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((14592, 'cdc1cf0e83d8487de5daef045e0233352911a6021c92b3cbe82c8e1cc0298692'), (15619, '919b1ae2b40dcde5ca4bdff11ffc09d3d55c936cac26ae002b5b15a14e86e8d8')),
    'core/python/gxtxt_function_object_host_v1.py': ((38174, '126069b61ae3ca11959a0d74805fd06a7075c6cbf84d0854f42cc5d0e2a3de0f'), (38582, 'c70d6aed2254aff46148473ae9304f4263941d19c378a9506e6c75d9a755c0ed')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((23224, 'd0697bd23c4ca3a7a7e0ba89ee4b82c7014fac9b5e8d5696a976a12bc930f725'), (23328, '0a068053745f92809b9d40d91d1f1f21b8be3e1141c8764ad7486bb441c2bdbf')),
    'core/python/gxtxt_script_bridge_server.py': ((71135, '68d3ab07db223113192f027b4a14a7f52b24be06b0db4e08859a19fdc1f6ceb1'), (71589, '2c9d29021a02e6a8a7402143f857b6b493b54612057e996f275227b1057094c8')),
    'core/script_bindings/mathematical_model_provider.py': ((28369, '36a8461e2dce8612f8f97d81cff5d3faa84c8afd63c9a0b6e943b83756904af5'), (29228, '16a46a87eb266997e60df23806e513da416e8c539a0817289af732d4d131e43b')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((228814, 'ef33190a7b242444680721826868a7c32b68f4cf63b650a13424fc2e506ff0de'), (233728, '77b8e97168e04666bde720e5e6ea948992432494d8cf618bb9bd2465c89726bd')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((763617, '409e01e18f8e6df1bb66515f57e48baafb1d823c9f82cd7ea56fb1467d05aa70'), (813736, '458be5e2207a9b9d918ad34713e3de26db99f4f09c3b323970c8664cb853b496')),
    'core/tcl/mathematical_worker_v1.tcl': ((43414, 'fa64985e9cbcb5f900baec19651cd47af5e4ee723e03bec5241e3a7157b50eaa'), (43448, '53d68aa10fde9705b31f80d74406760215b78894a4f09c79051df196e0fdfda6')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((20665, '6f0049e672f39e04e2585fbf69f3ba5f262557cdc890caacd726a8611be03b50'), (21369, '04bb6a3bb5b02dfb37b7651a5734f23f3d8f4783ff7b70850927816e7936d1ae')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '82eef2ab0a5b7e0a9db9b2dad499637662169843d99d63c4894074d429bcb9a6'), (14312, '66a5e3dfd5bdc2ae7f71f4f16bb8a2faa6f1c0a69b696dcb4ec04caf199648e8')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '82eef2ab0a5b7e0a9db9b2dad499637662169843d99d63c4894074d429bcb9a6'), (14312, '66a5e3dfd5bdc2ae7f71f4f16bb8a2faa6f1c0a69b696dcb4ec04caf199648e8')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((29460, 'f2eca15fbc6b58ce44b7e2ca82eff14ce8754967de27413da1b4713e2070dc19'), (30862, '43bcb0a255f11efd5472094bf1334b5f0c0b0724fb8e5364af28f5b28fa68777')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((62338, 'e7473d62350143eda331d76af8f1a43ed9053f6fcde3065bd3a3973621b7732b'), (65843, 'cb3f3b7175fa9ba6af5003205ff8f798d27c057413f9d0e1742bf1f2e72c5b2b')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, 'df8958aa9ef4bbf49a6ce162f5794a739a58d2ac088fda8398870b98d2f12511'), (9599, '6c7b28ad2bc0ccf0e7bba980473fb070f87a667c7f3b4823a58ecf43b38b6d6b')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, 'df8958aa9ef4bbf49a6ce162f5794a739a58d2ac088fda8398870b98d2f12511'), (9599, '6c7b28ad2bc0ccf0e7bba980473fb070f87a667c7f3b4823a58ecf43b38b6d6b')),
}
PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG = '9dfc1070b681221cd21917795e51feff8b46405a863a984fa23c60f8debdc890'
PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_MANIFESTS = {
    'function.accepted_polynomial_v1': '5feb233b9a5c5cab853c967aa6b9624656b09235fcf3b3b89432730e86d32af6',
    'function.finite_sum_v1': '1283d8d09206cea118769632d1374932bb52a92a7a888297ed5e12f2517c0e43',
    'function.fourier_partial_sum_v1': 'a117147bb8612783b256b2f9b6b65ec159e8a5b90c4ee82f6c8b3b68a5612d5a',
    'function.functional_series_v1': '7e5ac95803ccc1f355f8cc60d277c39c5946abdd834950bb82502c89882fce06',
    'function.koren_static_6bx7_v1': '1cf62c1268415a347b30cfb14830e5c4de9e5f9d5f3a624f2544baa3e5bed872',
    'function.laplace_rectangular_pulse_v1': '08ccb238d93d4da951b95ebf4940065bdfc43764a3e665984e74d66763105b55',
    'function.physical_surface_v1': '14cb05fbf1da3a47935ab5672fa42fde71961f0712b5835cc1ea97cd9c3daaaf',
    'function.piecewise_real_v1': '7ebb9494d1e8291c3b6cdf1980f8b60b8a3fb73f15424862237558f45af2c6d6',
    'function.quantity_pointwise_sum_v1': '7da4c99ef2ae41b472fe47c70a4e3b33b488e919491517efe5ce3a756c83f02c',
    'function.quantity_real_ast_v1': '7326ed74368e6a7f3570cec4e8a53aa4cfff298a3d7bbcbdf7e72884a661923d',
    'function.scalar_real_ast_v1': 'adcae5b46d8d6704ef056f1c66808d2db4afd8645b1aeafd38d3b2c794e76757',
    'function.variational_quadratic_v1': '196272663170f5d63bdfd3d8e0427c507e66ca8acd09dbef802db9aac5d4271d',
    'polynomial.scaled_binary64_v1': 'c5c812f1a9c60b3fd452c13d2e033e19d47b365b750be530d9aaef367e9d7984',
}
PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_SELECTOR = (405999, '93626dcfbe8bf87c0263f18c094c69eed8159cdba9fee5741f706a3213843b6a')
PIECEWISE_HISTORICAL_UNIT_EVALUATION_TRANSITIONS = {
    'core/mathematics/piecewise_function_source_v1.py': ((7820, '8a3472eb69627481ee44fc8635a52182c70c264838d010cca52247ee8da6c1b7'), (8596, 'e6d08e0a63aa486424862615cf96f12d3a6dfc084ee11f8f11fbc0acd9c9c922')),
    'core/python/gxtxt_function_execution_v1.py': ((36477, '6559a0f4d704d26b2502ebaeca0144b0bec2a82c6a212d577da41d0ccc187465'), (36509, '7faff442f1548112f89a05ed762ff7cdf01bdadf699c3879661cb9193ced8828')),
    'core/python/gxtxt_function_object_host_v1.py': ((38582, 'c70d6aed2254aff46148473ae9304f4263941d19c378a9506e6c75d9a755c0ed'), (38777, '270dd8e2bab86f4904f533ed078a6c432f816e8465785eadd526657df9155747')),
    'core/python/gxtxt_piecewise_evaluation_v1.py': ((5546, '3739fbb431750b82f6201a0cba56358abd04b318d8727959f105fea3ab8ea701'), (5706, '92ce02f218d5aacae64e47d0bb9081e00aca367414833af2e42764ddae30031e')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '6c7b28ad2bc0ccf0e7bba980473fb070f87a667c7f3b4823a58ecf43b38b6d6b'), (9599, '487871e21a703eb9de4ed1c1fe83c5c0eb12a44cefec6f8d738463af807934be')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '6c7b28ad2bc0ccf0e7bba980473fb070f87a667c7f3b4823a58ecf43b38b6d6b'), (9599, '487871e21a703eb9de4ed1c1fe83c5c0eb12a44cefec6f8d738463af807934be')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((51686, '467da9d0cc9151b523e7a1a254fda86a5f1a89a4d4a5590993e206c0163a52ea'), (51679, '148d2f2f094105660548bd873353f87284ccf2030efa1639a3e995083376f03f')),
}
PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG = 'd28b98141351d3ffd2701d6a813044daf1091e93e566dffcf319e2a70323450b'
PRE_SERIES_HISTORICAL_UNIT_REPAIR_MANIFESTS = {
    'function.accepted_polynomial_v1': '3c6dd477722042c7fd9caf61c8822cdd1cc38b33078c9265f6acfd93857c1f42',
    'function.finite_sum_v1': 'efbc6263f1728df683fd687089f070518fc8e1d557a7d26f7a6de656a2a25122',
    'function.fourier_partial_sum_v1': '0ebe7dad56051d7a059046f7f79df7324b3c3067d429f7a66c0649dfb6f3678f',
    'function.functional_series_v1': 'adb1be70a0174878f974388af012f073d00e67f97d50899cbebbada9be074ffb',
    'function.koren_static_6bx7_v1': '80a3310b7e96aa0c02fef5c837cc2e7b73b28fdb69dea5b748422ca2ccb59667',
    'function.laplace_rectangular_pulse_v1': 'd4aa71b47cd114d351541be04ed02935b277c3fa31b1f75b5d4eb42f085121f2',
    'function.physical_surface_v1': '2267ee84a4c3ea8744cef9ead517bb0d5c1dc55dbc394d29e764d5fa64db326e',
    'function.piecewise_real_v1': '77019952c9dd307a238a8d00995e1eeae38d9b6758163a8a802432116c8c465d',
    'function.quantity_pointwise_sum_v1': '69351c2ec934d7e48bf5a0f66538e9bbdf1546760b343fdac20b5793e7c5590e',
    'function.quantity_real_ast_v1': '228efc9334a889a039d139db1296358575445a82564a3e3d83f901e7812123b7',
    'function.scalar_real_ast_v1': '45de873460cf6a342abc0d130911e874a64317ff1af09dc33e122f578b7c72e5',
    'function.variational_quadratic_v1': 'a40aa52f141721aa052ef9428ef91d4b9c2a3b07cdcab7210ca7018139fdebf1',
    'polynomial.scaled_binary64_v1': 'f032933ace18b75243d9db98e426d12c5e2ec09f1afd68c98775c3cc497548c1',
}
PRE_SERIES_HISTORICAL_UNIT_REPAIR_SELECTOR = (412079, '0c0a0e7e3cb8bfd5d046c2cf57151af636209a7c9a4a6057bed119fe24cab111')
SERIES_HISTORICAL_UNIT_REPAIR_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((38777, '270dd8e2bab86f4904f533ed078a6c432f816e8465785eadd526657df9155747'), (38830, 'f538943dc8f2831a8889a72dac9a6738c53754d95800f236ca1c2694af1e318a')),
    'core/python/gxtxt_geometric_prefix_evaluation_v1.py': ((9800, 'c5d3d133d220858823b16d95c56896e6e63de59c506865f9880f50fd952af7e0'), (10692, '622af26feb2c25e64055b77f3d3f076434dca883772041c8c2604aee4c7f5971')),
}
PRE_FINITE_HISTORICAL_ACTOR_CATALOG = 'ca964718d807bb6edfff4e97632b71f8bebac7b542509fdd47bf748cc43e1f15'
PRE_FINITE_HISTORICAL_ACTOR_MANIFESTS = {
    'function.accepted_polynomial_v1': '9be16d3ff49e15faa569e317c9551c3cef94cc0e00c16f9aef2f22e8520d461d',
    'function.finite_sum_v1': '5f57ef8bfe3048aae41e1a1324510a99964c6ec97fd41b02d76c641439f68c1d',
    'function.fourier_partial_sum_v1': 'a670d030b9eece6d1306871d68b28f799ab442589f6d8cf9f8bec19b2e4c5e2d',
    'function.functional_series_v1': '46eafdd60e16aa1924439666e14c98a406ac54a37c65c7a21d482581c318adac',
    'function.koren_static_6bx7_v1': '0334a776a1958705db9d9130705efa0a632c3543edc8cf2e4520e4bce20954c5',
    'function.laplace_rectangular_pulse_v1': '3c4069b892b7ef462201423b885292f50f854cd694255542f9650321645ee280',
    'function.physical_surface_v1': 'e7acbbce05bf19433e54650978cb9f72124942d87f105aa7581ea2832a0db4de',
    'function.piecewise_real_v1': '4a2911d8b9fa186e975a61fdc4c05128e21097131a5ce62b3c1c8c2f7a294bcb',
    'function.quantity_pointwise_sum_v1': '9da548dde961a9f43920b8a5aafaa5063f5787d75219689aa96af7ce7ea22f22',
    'function.quantity_real_ast_v1': 'd12d2dced035d74d2502d69f03a205c0c6a7a57e4eab5c9bd1441759afcc7393',
    'function.scalar_real_ast_v1': 'cbf6f00d38a85bc9ee1429372a102dae09957db5cbf1e04cb598d01a9b735a1f',
    'function.variational_quadratic_v1': '934f3e1b85ae499e60c6403e69cc7efe218cec39fa5dcbba1a146104169cde11',
    'polynomial.scaled_binary64_v1': 'faf2881954fbd73003fc1563124086671a1b786ba56738a07edc319f21bbb517',
}
PRE_FINITE_HISTORICAL_ACTOR_SELECTOR = (414904, 'aa7643e6c337ff8fc3c18603654db3c81a647a48c7303ae4965d17b2faa6e602')
FINITE_HISTORICAL_ACTOR_TRANSITIONS = {
    'core/python/gxtxt_finite_function_evaluation_v1.py': ((24047, '360657b7d95a93ce235ba7b69a9f7a2d3af9d7ca6d1eebb4e33c1e78cb0970c2'), (26149, '69bd8c34b9760ebd1ad11fb58864bef57a18e401f2cfc43c9e91e2d246f07d6f')),
    'core/python/gxtxt_function_object_host_v1.py': ((38830, 'f538943dc8f2831a8889a72dac9a6738c53754d95800f236ca1c2694af1e318a'), (38856, '61260f34dbc967557b2956cc7de71b66b281f1fcc865aa6a410599a4e6ae4851')),
    'core/python/gxtxt_geometric_prefix_evaluation_v1.py': ((10692, '622af26feb2c25e64055b77f3d3f076434dca883772041c8c2604aee4c7f5971'), (10236, '0b745627ca94558c9417dfa370ddccba8f18f8c354fe0e1265645ba78132ec42')),
}
PRE_C111_LAYOUT_CATALOG = '741542b0e25655e8f04e297e50ad1f30b2fab200c0f94037a0f39ae0dc5c5a7f'
PRE_C111_LAYOUT_MANIFESTS = {
    'function.accepted_polynomial_v1': '9793fc701a250276b2ed2a341a2479772e49a280563802598d7cac74aad165e6',
    'function.finite_sum_v1': 'f9a2a4985d2b6bb18ece4da8e0458464e5c27f8104259bcc14bdda9e3398fe1e',
    'function.fourier_partial_sum_v1': '0f0ae26f42d19027202c64216f375ec39f21e4454244403dd7a23bdc12be6d09',
    'function.functional_series_v1': 'f717eb5127463405f2951ee4b79c4268ede11d67f128a1e0e6147461c3430527',
    'function.koren_static_6bx7_v1': 'fc354975d833ee700215fa95d7c2cc49a90d4762bac5a985f93505f3fd293b55',
    'function.laplace_rectangular_pulse_v1': '1a6946209b9a5284302a94501e174397ec76b1fced1778816898144d8da4beed',
    'function.physical_surface_v1': '4838bf11080e86b5b385499f7e6ed6b9e22ebce8c1065dbc2a36e2e659800ddf',
    'function.piecewise_real_v1': '81d0e108380ecc60e3b8ad8959e47443bc26a7afbe592d2331a9c1294c44ea3b',
    'function.quantity_pointwise_sum_v1': '79e639c3e8032078141ff49a278598d156a18722d2a53cf6637f0b49e8e4f6ee',
    'function.quantity_real_ast_v1': '6452f888c785607c345122c359114739938a6690de428c7c39849986569e408d',
    'function.scalar_real_ast_v1': '501a49152d44ebc5a93793d8fa870ab38ced7326afba9027345a6b984887c5f0',
    'function.variational_quadratic_v1': 'e6ee0601725962ae8a28bbb81143b7e12ce280d109f1a3b2413648092bf5bc56',
    'polynomial.scaled_binary64_v1': '5b95f9a2b76734d256708c05840593539f0f3292c7c09820a2d382a61a8c7856',
}
PRE_C111_LAYOUT_SELECTOR = (419880, '781ea5d79a6b58038577430706b9cdecf8180baff6192b3cd29039539ae8ca4b')
C111_LAYOUT_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '487871e21a703eb9de4ed1c1fe83c5c0eb12a44cefec6f8d738463af807934be'), (9599, 'a0a9ecdca60a2a210060a39a43a7f044b511c4df0877b14a9486e7a03e468167')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '487871e21a703eb9de4ed1c1fe83c5c0eb12a44cefec6f8d738463af807934be'), (9599, 'a0a9ecdca60a2a210060a39a43a7f044b511c4df0877b14a9486e7a03e468167')),
}
PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG = '49e5ca94574d75f829c101553c17fe605ad2bb6e64779d3c97ddb48a661b602d'
PRE_PIECEWISE_ORDINARY_DERIVATIVE_MANIFESTS = {
    'function.accepted_polynomial_v1': 'b7b546c9da6bcb026635835eacb8d22ee0015c03745d4336e6da905e02e02a47',
    'function.finite_sum_v1': '0347d9b5dfbac4673d5f01a4b299df69fd38510121e40287cbf745614027a50b',
    'function.fourier_partial_sum_v1': '6404f3215eaafeec530c66b78ff6e6fee1d320e8b652e71c912477455b5f8415',
    'function.functional_series_v1': '184497a2b9c3a971e0ab4a75e3efec9f5ec35732757a97c4c09d2c501b6ae616',
    'function.koren_static_6bx7_v1': 'c997770474ab4ddbf304338f822ab6e2ed5c811156691ab76319c0897ca0bd3e',
    'function.laplace_rectangular_pulse_v1': 'e65a77a33062d68bd8d9aa0965e33c32dcd1f6a752e0ecc14001a76936b09ec8',
    'function.physical_surface_v1': 'f51cd9f90a6d05643a84979cadfb6cae68967742f7ee11d69d9f90bf85f1b2a1',
    'function.piecewise_real_v1': '654a10a112ce45c1de108a608a6279a0dd04f058e668878a3c3a2ea64a0d3132',
    'function.quantity_pointwise_sum_v1': '5e20514dae6c15d81afe246ae4a9202dab18662f6a3b0653c17c30e7a165a954',
    'function.quantity_real_ast_v1': '27f758259c4285e9a5488556a4bc631c2d161567d9101b7781ce6135b052eceb',
    'function.scalar_real_ast_v1': '71aac3845c0f396e5a7c9900fd853c0ca7010b1b3405850e26df82f1e28cb599',
    'function.variational_quadratic_v1': '8bb643a1e9c2af541f555f6a0a6b5d0754f658728c02ca848f7fcb270c685c42',
    'polynomial.scaled_binary64_v1': 'f81302430eec3aa6fdb097ce2e59f975353f5373d43c98f705c61aa3a7ce3f30',
}
PRE_PIECEWISE_ORDINARY_DERIVATIVE_SELECTOR = (422408, '18333bf952c40a710e2408d8d1441f509e36f82ba140d97601679b62fc4ef36c')
PIECEWISE_ORDINARY_DERIVATIVE_TRANSITIONS = {
    'core/mathematics/piecewise_function_source_v1.py': ((8596, 'e6d08e0a63aa486424862615cf96f12d3a6dfc084ee11f8f11fbc0acd9c9c922'), (9972, 'ac48e76dc0778a0c3009ad4158024633567a6c3ff93dc47c8622777c2c2181f1')),
    'core/mathematics/piecewise_program_v1.py': ((7009, '21ac3befae8f1d669c12b17bd38526f4e175d57634ec512f86726be8e29fb3fc'), (7059, '712196d071a721396289e992228880621ae7d54a2198d91822ff42aeb2c59d76')),
    'core/python/gxtxt_function_execution_v1.py': ((36509, '7faff442f1548112f89a05ed762ff7cdf01bdadf699c3879661cb9193ced8828'), (38116, '77beec9ecf27a6a42d9883a1ce43aea31e78b5ab1f8b6b006d8e15720b473d30')),
    'core/python/gxtxt_function_object_host_v1.py': ((38856, '61260f34dbc967557b2956cc7de71b66b281f1fcc865aa6a410599a4e6ae4851'), (39744, '63e9163e31ce5540533d797629bee71db4ceede8f89514ee9f71e6d9fcb520d0')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((23328, '0a068053745f92809b9d40d91d1f1f21b8be3e1141c8764ad7486bb441c2bdbf'), (23525, '1b447279e0b47cb50bdd41e8526371c30be369e654ef7e350ce8f53ba6a1ddb2')),
    'core/python/gxtxt_script_bridge_server.py': ((71589, '2c9d29021a02e6a8a7402143f857b6b493b54612057e996f275227b1057094c8'), (72072, '9385f56f62867ad45c71c7e5b93a3fdd2c89ca4567ddb86ebb9dcb7ab9fdb8ff')),
    'core/script_bindings/mathematical_model_provider.py': ((29228, '16a46a87eb266997e60df23806e513da416e8c539a0817289af732d4d131e43b'), (30107, '954995002998a708260642da734b98df41c0a918326cf8632eea39e3cac6951b')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((233728, '77b8e97168e04666bde720e5e6ea948992432494d8cf618bb9bd2465c89726bd'), (239174, 'eee38baed1776c6a9b8bbc42f55647c06b64bac9d570f72a5c0d1fcf8fc715f0')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((813736, '458be5e2207a9b9d918ad34713e3de26db99f4f09c3b323970c8664cb853b496'), (864835, 'c8796ccb0ea201874e3d97c39c355473e40c7c17b96eee8047f7f640448140be')),
    'core/tcl/mathematical_worker_v1.tcl': ((43448, '53d68aa10fde9705b31f80d74406760215b78894a4f09c79051df196e0fdfda6'), (43485, '0e4bd3e3369d8bfafc6a2c1b7a2eb82961be289219612f8a7a34e7dea0edb36b')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((21369, '04bb6a3bb5b02dfb37b7651a5734f23f3d8f4783ff7b70850927816e7936d1ae'), (22089, '4529abedc8a5caeca276e7828ea464019a8a00475b7e5a7be5054019ddf0eb4c')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '66a5e3dfd5bdc2ae7f71f4f16bb8a2faa6f1c0a69b696dcb4ec04caf199648e8'), (14312, '0578a53430e2f354327dced86b3453cc41d4c26ed3d2b137d93ffb8016e5e78f')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '66a5e3dfd5bdc2ae7f71f4f16bb8a2faa6f1c0a69b696dcb4ec04caf199648e8'), (14312, '0578a53430e2f354327dced86b3453cc41d4c26ed3d2b137d93ffb8016e5e78f')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((30862, '43bcb0a255f11efd5472094bf1334b5f0c0b0724fb8e5364af28f5b28fa68777'), (32296, 'd6eae3bf16ee87c2f48728b97926b964bdf15cc6eeb0770d0c62715cbcfd4f1e')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((65843, 'cb3f3b7175fa9ba6af5003205ff8f798d27c057413f9d0e1742bf1f2e72c5b2b'), (69428, '167e2bd8e980e4c7623fc1f5567821be78f8f2b8f49815d282c3a7063332f0d5')),
}
PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG = '8463dee65cf1eebb2ad4d3ddc12349e2c9b74866301ca66ef6c6968451a27d80'
PRE_PIECEWISE_DERIVATIVE_ALGEBRA_MANIFESTS = {
    'function.accepted_polynomial_v1': '21d1d12231c5fc73e6b97ccbe6367adcb1379e64b69dada4021b9c993c9dd3d2',
    'function.finite_sum_v1': '17be7f75b634e14dd99c4dbd82caac764c1463ed36fb11bb305a6a9e6b82f295',
    'function.fourier_partial_sum_v1': 'c67436dcffbc90aa9082921f260dc67e159780fdc83e9990e98d866438aed852',
    'function.functional_series_v1': '4cd71ddcbd5f4561a144eb7b066e3af40eee8a720ee52133e1df34cf43bfe57e',
    'function.koren_static_6bx7_v1': '64ad421c44f19b82c24998c8f1e8a31d58fb3feeb144654c87a22f78c460d68a',
    'function.laplace_rectangular_pulse_v1': '5a70451994353075bb8a827598467fd49add68b4e6dbfeee60368140be8ecd94',
    'function.physical_surface_v1': '7a81564add49a77599dc796b196179750ca830d7133b80143081884d07f74e97',
    'function.piecewise_real_v1': '909b58677fca2f98099a88e0eca37300eab5e68b82866fd06bddff58f60e5d07',
    'function.quantity_pointwise_sum_v1': '777b658b24369385b6977fc34bcbee959540bf3db2c2027e84f155d0c25329ab',
    'function.quantity_real_ast_v1': 'fe59140d53449b568d163f6ee01d22fd41625543ff3b97f5ad6fa516db6b34ba',
    'function.scalar_real_ast_v1': '9066dd5fa5d281c918349f72d38c9dfc356e5d73bcfb5930fa4b72526e79ef5e',
    'function.variational_quadratic_v1': '7c3ce5f51cb00e4984d8a685447a257a5380bfb89443319603073daee828c056',
    'polynomial.scaled_binary64_v1': '7d0f3f720007607afdab75db72d77605d38e9f12f100a2dc78943427969b6a3e',
}
PRE_PIECEWISE_DERIVATIVE_ALGEBRA_SELECTOR = (433931, 'f6e8ab3f5b4aa7012f286f9d2859007df8ed9e15386d71d2e14914798bb14c30')
PIECEWISE_DERIVATIVE_ALGEBRA_TRANSITIONS = {
    'core/python/gxtxt_algebra_samples_v1.py': ((13112, '5784c62a68595d404dd8e73fbb438409ae9e70daba9a7a102e79ea49ceaad224'), (22945, '1754346a68b4b131270a933e0e5a35f90b1072742ab44a66b6ef680e24b60aa6')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((15619, '919b1ae2b40dcde5ca4bdff11ffc09d3d55c936cac26ae002b5b15a14e86e8d8'), (16723, 'a1c7f4a98c12fab5e0e839a4150264e5f5099d0f1f4e2b550bfede2534b5c0c9')),
    'core/python/gxtxt_function_object_host_v1.py': ((39744, '63e9163e31ce5540533d797629bee71db4ceede8f89514ee9f71e6d9fcb520d0'), (40206, 'd488ea362819e18651f0fb42b4b5cc1061508dacd8813ca5fdd0d9386930b834')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((151410, '1056b1e1816c1d026c076fbcc4de8c5c99e12734dfc440149b9a3b1731a80f22'), (152165, '3ea488c00d32c98c85a8391da641142dc46ee68d4b23c55919f64b4cf5fac3cc')),
    'core/python/gxtxt_piecewise_derivative_v1.py': ((11698, 'e4e962599b1e9ad60eebd55f6573fc6cd24f1867ced00218af081620d4343aa8'), (11958, 'e4aff7e21e47fec2359eb0b0b7303545056d762b77211ff8aedab3fdd9ef6659')),
    'core/python/gxtxt_script_inspection.py': ((39970, '8d6ac0ef598356cd2dbe5dc129eb04a3f4533f051ef21812c6cf8e441a8353b8'), (40908, 'c7ac8662061813f455f29a9ed2eefd71b9dfb8099f38dc4ddbe8c286158724e2')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((514113, 'c3519849c81902e1df3e99b54be18467fff0774cfe495c0970462102bfe1d6f9'), (515496, '0f4ebc08d2f3f6c6953be17cc511316a8cdafa50b9842e9c81ccb7ae59e1b298')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, 'a0a9ecdca60a2a210060a39a43a7f044b511c4df0877b14a9486e7a03e468167'), (9599, '9a7d041e99627e1de210ef6e8e7af0f8d1c670e68229d749acc3fba465e94b93')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, 'a0a9ecdca60a2a210060a39a43a7f044b511c4df0877b14a9486e7a03e468167'), (9599, '9a7d041e99627e1de210ef6e8e7af0f8d1c670e68229d749acc3fba465e94b93')),
}
PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG = 'be0a6ae0a35329c662a5e29223e2dc50505ac0feea08a003015bfe893a066cd2'
PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_MANIFESTS = {
    'function.accepted_polynomial_v1': '4912d57116ceef4fe213a8a722c23fff3ef528de7b65328f9fc7cddb77428c3b',
    'function.finite_sum_v1': '18e9051f5d4b25f57eb669dc836f1c6e4786bf2e83f9fa5c0f0b546678ab68a2',
    'function.fourier_partial_sum_v1': '431e13c0e9efdadc75a1c6a1d666b0c18ddcd1459fa2f8c86e2d8e3ef7890082',
    'function.functional_series_v1': 'dad84b9cb1139dac986c59df576f2011bd6ae4e95df188fb5f369bbb937c4775',
    'function.koren_static_6bx7_v1': '08a0d5a3af200d36369f81a8908a6e810bd5ec31ac3eb073eb3d12e6664d7ae2',
    'function.laplace_rectangular_pulse_v1': '0343da6eb56ff74a62afdec45c9eab8f999023f6cf8ccd9a5b733c50dc2b27bc',
    'function.physical_surface_v1': 'db4996224e835bfed965069d28b9e3221c099d871f41336479919c2d9ed84a9b',
    'function.piecewise_real_v1': '58c4f630824c334a5cdcc7f34362f06e480a118a11b7a94f00ec76186f123fac',
    'function.quantity_pointwise_sum_v1': '20a26fd63ab56c6f372c93a59a70d71b66ca67792661e4e9436cb768da284066',
    'function.quantity_real_ast_v1': '42a4f658d62a0ed8d4bea93363f8df3736cc6ad5b2ebae0381c5624e6db237e7',
    'function.scalar_real_ast_v1': 'eea0c6bfa74dda50414c2c262a3e5ef8b761c2e7bc8fc0f3288cee7dd4dff4c5',
    'function.variational_quadratic_v1': 'eb10a19d18669c8796fc2991bd925d4578c1ba59e4d20f533a42e9cbe2092f88',
    'polynomial.scaled_binary64_v1': 'c5930d3844b34cbd416266b21d2fe9ae43ec947cf714efd39e8bc60da054c86e',
}
PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_SELECTOR = (440923, 'b7629ac52528dd1a33de759e62ca9ea2d48a1f64ddc2f6c2e54e28a2b8374a92')
HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_TRANSITIONS = {
    'core/mathematics/retained_polynomial_addition_v1.py': ((11488, '69b7f391af9a9091e86ae196c3b094fb69c769f10a60144ab635a2475365a753'), (11850, '206de56527fe6e0d80dcb685897e710f98e389c37b7e32c7a28e7ace6d1c3d4c')),
    'core/mathematics/retained_polynomial_publication_v1.py': ((3777, 'c227a465eda9db31fc0f27739a0b5145966d2fd051a1127bab7318848262c898'), (4452, '7cab3359e70ce85fbb44c0fe7f02e19f381c6ab5dd9319adff5b021ecf81471f')),
    'core/python/gxtxt_function_object_host_v1.py': ((40206, 'd488ea362819e18651f0fb42b4b5cc1061508dacd8813ca5fdd0d9386930b834'), (40665, 'a502dfc01d9e2d5ac4f3c52cad35801f539e9ced426d3885cd22cceb116d735a')),
}
PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG = '40b57275cd92d88030460043cabc354cd6b36763d76c961318ae956593c3a43c'
PRE_RATIONAL_PARALLEL_TRANSFER_MANIFESTS = {
    'function.accepted_polynomial_v1': '7f8ff85f77323913dd7d1f2d5f2e96992dcf833ea61226183a88cb00a172c30f',
    'function.finite_sum_v1': 'abdc2338065dd55a356bbe27a6bcbba01ee73df0b819acedfeb4517538d656d1',
    'function.fourier_partial_sum_v1': 'f13d46b989d91ce9ea67d80529f3b902f5fad846fece64105ae7080ae79073e1',
    'function.functional_series_v1': '3bf7c5c4c119abe4f637bd480ef93b12e64179ffb7681649bc9e2c153e2a71f8',
    'function.koren_static_6bx7_v1': 'fba743b7ad9c44a5d09eb80c5eb8869fea921a38a4cba46fa3e0b106459284c2',
    'function.laplace_rectangular_pulse_v1': '4501f83d022f3207c1ff76c035b1b0be35b211f00c81312aa0e8031200d87478',
    'function.physical_surface_v1': '5fe6d720456be9f2227c63e69aa8204b454e14d916a6d157ffa9e50e7ab139ef',
    'function.piecewise_real_v1': '45350252cabd54ed90b3fc412dc608cc75bda531a0aeee3c138e7efe2f26ff59',
    'function.quantity_pointwise_sum_v1': 'd7ba165b16748d1b0709e9c43d145aad36cbd1e74072db56b42af48de786e4f6',
    'function.quantity_real_ast_v1': 'bbd248abc5e110eaa3ae714f0a3a3a7f45c22ca1948e8496350a23a468506683',
    'function.scalar_real_ast_v1': '4ccb56b8a0f2530d6ea4024a2605f3c8a80c0792b90d756153b1b569f6f2852d',
    'function.variational_quadratic_v1': '2c56dbda937e52803fcce6d39f049432f5d94a5db7f17a813d7bf7f62c713e8c',
    'polynomial.scaled_binary64_v1': 'b331cf7547f0083c659187c5355527348b69e74a02bbe382aa6b2bd93b6b82a5',
}
PRE_RATIONAL_PARALLEL_TRANSFER_SELECTOR = (444634, '2530d52ed24ad849755a16fac2cad830ff3581656dbc28d7735d7658fd919c7b')
RATIONAL_PARALLEL_TRANSFER_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '9a7d041e99627e1de210ef6e8e7af0f8d1c670e68229d749acc3fba465e94b93'), (9599, '136283d718a56c8e9d3f8c3d83f4a833b48ebba5b722d16594c6742014bec050')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '9a7d041e99627e1de210ef6e8e7af0f8d1c670e68229d749acc3fba465e94b93'), (9599, '136283d718a56c8e9d3f8c3d83f4a833b48ebba5b722d16594c6742014bec050')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((51679, '148d2f2f094105660548bd873353f87284ccf2030efa1639a3e995083376f03f'), (55351, '4cbcbd8d5c8bbc3ad72169c9d8125476da32858caeebfe2dcabd6f0078d58e11')),
}
PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG = 'a9912da614485da97aae9f00480a632c8f163bc4d3e8d66803bced444677f546'
PRE_RATIONAL_QUOTIENT_TRANSFER_MANIFESTS = {
    'function.accepted_polynomial_v1': 'e8df0e385ad52eb28715c8e2b566106b0950e5e8bb9a3bac05732d34c8f566ba',
    'function.finite_sum_v1': '8ee9571333bb8cd18439552b2fb121f224d7df115ce818b0ac06e5190a463e3f',
    'function.fourier_partial_sum_v1': '80ea28afb4acb37cd5cdce9bb82dac51ed439a56b753a5ca525db403c2c6562e',
    'function.functional_series_v1': 'f1d8be0e854435770e8e1cde0dffb6f8df4b94b6f6a474f804407d751ba752e1',
    'function.koren_static_6bx7_v1': 'c5df7d9f9dcac65810b67bd62a7b4969251ff63e9f1cbcbfd4f67ca9494d4376',
    'function.laplace_rectangular_pulse_v1': '567e90a7e895c607741c57a2554358018255814dbf15023c56ca3cde2b9303c6',
    'function.physical_surface_v1': '714182a5d3312c761189da2604ae515fedaba551d635a04d0a2fed6e0a991313',
    'function.piecewise_real_v1': 'e816c1247fafceaf9216e93f095615b44a3a918355f233a69c4a113e03ee1c89',
    'function.quantity_pointwise_sum_v1': 'f2db930c9cadd42b2020b48d89e2341bb5f094db9d8721eb1822160eeaa597fc',
    'function.quantity_real_ast_v1': 'df2a9b52e9d14817e1e20640b1ff6d2978313e84dc12faf8bfa24d4ddd07a635',
    'function.scalar_real_ast_v1': '2b7935de57e33bc0f8dc504842ee8fc0275368476c228fc836cdfa0dee06c7bd',
    'function.variational_quadratic_v1': '47ef3ce702bfbc93295a2183eaf48caa769efe670b601b95784f47efaeddef2f',
    'polynomial.scaled_binary64_v1': 'c0a51c21f20ce9117e241ab75edfeb152465bde59e353c6e7ad17e3df9eefe74',
}
PRE_RATIONAL_QUOTIENT_TRANSFER_SELECTOR = (447758, '5885ba75b05535a7d0c71731d84f70b5d51a748a33a0af86c634a4a9d43a2f31')
RATIONAL_QUOTIENT_TRANSFER_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '136283d718a56c8e9d3f8c3d83f4a833b48ebba5b722d16594c6742014bec050'), (9599, 'cc5d948d841dc427acd42560eb485cf9b40bfffd41cc21eaf469e5489b90e794')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '136283d718a56c8e9d3f8c3d83f4a833b48ebba5b722d16594c6742014bec050'), (9599, 'cc5d948d841dc427acd42560eb485cf9b40bfffd41cc21eaf469e5489b90e794')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((55351, '4cbcbd8d5c8bbc3ad72169c9d8125476da32858caeebfe2dcabd6f0078d58e11'), (57513, 'e8c5e5afda73353855be2ac6f9d864208416e739d1b2477adb95ce22f8cc21c5')),
}
PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG = '02d5a5dca2ffec3d0ceb9777b3dac1ce03d6bedbfe135f01634823c7137ce106'
PRE_KOREN_PARAMETER_SENSITIVITY_MANIFESTS = {
    'function.accepted_polynomial_v1': '964e2f1471f5242846d69cd5195e464cefae8342571d208c941def9b477a8248',
    'function.finite_sum_v1': '06e9176e2c5f8c7301a13d98a84a0a6c2b603d97956b583fe04fd319c21080c7',
    'function.fourier_partial_sum_v1': '775882e2865d1e28a52a156f87c4a55f38a0b62cf9d3c15a6bb8933e6012a149',
    'function.functional_series_v1': '63cfe6006acb82a56fbdf38bec810b3cc62a4cfc8d990e1e34f9160c76e46d96',
    'function.koren_static_6bx7_v1': '679daf0e156a8c7998925618392b4ee14616bd3c05d96e6f74184c781de62f59',
    'function.laplace_rectangular_pulse_v1': '66336c0607423f2ad398c2e0bf764cd13b6979ce70fde6efe7f760cea1c1d0e9',
    'function.physical_surface_v1': '666856792805adc8613376ad4faa8bad824bd8f4a664fca8a808c1a43b836ec6',
    'function.piecewise_real_v1': 'da2a3d7d34fe5957969e12a389a331acb34210e5e92ea2f540e863288e0e9058',
    'function.quantity_pointwise_sum_v1': '370cb11bbdee5afd209770dba27ac03ce5f5d576ab1419aa6a56ac1d28165235',
    'function.quantity_real_ast_v1': '9de472c1d94e72f55b715a4bafe7dc61e08bcbd6fa63bcdaad53dff9f2712792',
    'function.scalar_real_ast_v1': '742caeeb4bb1b840c5f45cdba8a68e36ff69d7180788c265e46fa50b9b88781a',
    'function.variational_quadratic_v1': 'ff9b53e4c937aaefd52c899f5999f3a4edee9817c6febab0b72c583807496c4a',
    'polynomial.scaled_binary64_v1': 'd7b70c6d5c2021122fd1d64f40c612e7bff8ecb183a2c2e5dbc94af974401a70',
}
PRE_KOREN_PARAMETER_SENSITIVITY_SELECTOR = (450882, '21f81b5da972e638d19d1ed8681741f625951ca9cddc1a3cc06ab7c52358c774')
KOREN_PARAMETER_SENSITIVITY_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((40665, 'a502dfc01d9e2d5ac4f3c52cad35801f539e9ced426d3885cd22cceb116d735a'), (40872, 'ae45e4743edbec30cee0bdcf26128ca7c1840ec87b147ffcdcd082c58a14da20')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((23525, '1b447279e0b47cb50bdd41e8526371c30be369e654ef7e350ce8f53ba6a1ddb2'), (23592, 'ecd963950dfcaec9251a1d7358ee16aa30c6d3e9af6becbe5b1f42f51a64d150')),
    'core/python/gxtxt_koren_static_host_v1.py': ((12802, 'f6ce3e87974ef7b7bd9a82827ed241e11bcb95a3f63cb1afe43849bd1e509931'), (24526, 'a15a1056f2a9dcba5850cbe0c30abfa37796b13b04deebba4dd01212c04f648a')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((38142, 'f4b50e2ce13baa942264377a906176a7eda525b61c32baa9d76499750c65a0bf'), (39346, '4785a29770bf9130286db669f48839f2504e067d3e9704c1b858e471b8943e1a')),
    'core/script_bindings/mathematical_model_provider.py': ((30107, '954995002998a708260642da734b98df41c0a918326cf8632eea39e3cac6951b'), (31195, '25552aecec35cf7dca9fb07134d997c0139cca3be5f5a5f81a745726e8be7df1')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((239174, 'eee38baed1776c6a9b8bbc42f55647c06b64bac9d570f72a5c0d1fcf8fc715f0'), (243103, '42c6400e28eeab396da2a06eabf999f223dfa21296758fe95a2ae1239f13ffeb')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((864835, 'c8796ccb0ea201874e3d97c39c355473e40c7c17b96eee8047f7f640448140be'), (869243, '100eb8e0bb4d8d7605813e1a9f01fb3376fb0de67fb759a3b15a7c56aeda7296')),
    'plugins/modules/math.numeric/NUMERIC_API_v1.md': ((199677, 'accbc9b1847cd552a513be3aa9d71211a1af9c2e12e90b0b2657efbb2d997039'), (201217, 'e15d673d996f678448ba9035107db4a245b014cc784303b6b049fa8eb3b54f4a')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '0578a53430e2f354327dced86b3453cc41d4c26ed3d2b137d93ffb8016e5e78f'), (14312, '3a437534cd7a2ee152ee36455161a4b0c0b9de7d5deae6ad69faaeb138e9f919')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '0578a53430e2f354327dced86b3453cc41d4c26ed3d2b137d93ffb8016e5e78f'), (14312, '3a437534cd7a2ee152ee36455161a4b0c0b9de7d5deae6ad69faaeb138e9f919')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((32296, 'd6eae3bf16ee87c2f48728b97926b964bdf15cc6eeb0770d0c62715cbcfd4f1e'), (34108, 'fac643cbe407015d86567959350b89564a5c4ec3cf7832bb01ff0512fdb79b32')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((69428, '167e2bd8e980e4c7623fc1f5567821be78f8f2b8f49815d282c3a7063332f0d5'), (72448, 'f82b337aa900907b5f3aa63e200bb8e1c98abd3bff5cb82f8460a23a8a5748ae')),
    'plugins/modules/math.numeric/api/script_bridge_binding.py': ((104512, 'e67aa0add06137af81e3ef9fb5e9a63ef2079aaba5099b2be53ce80bbdd0920d'), (105758, '9bd950ed8de4364b8fec62a25c489f389165944126aeb13c4c515b9e8e951aa1')),
    'plugins/modules/math.numeric/module.ini': ((16847, '9eddcabd640915c3ff0a6a6c335c9cece70a937028ea254600a956f6cbe1e637'), (16876, 'c4dc47d0bf0aab43f90e9310052fb7033b60b9714eca53271d1449b8072d08d6')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, 'cc5d948d841dc427acd42560eb485cf9b40bfffd41cc21eaf469e5489b90e794'), (9599, '939f4d905b38d149d21e50a454cfe9edd4e0dd28ab702fb1b0947ef7a224632d')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, 'cc5d948d841dc427acd42560eb485cf9b40bfffd41cc21eaf469e5489b90e794'), (9599, '939f4d905b38d149d21e50a454cfe9edd4e0dd28ab702fb1b0947ef7a224632d')),
}
PRE_THYRATRON_FORMAL_CHART_CATALOG = '5de496d913778d375f7c13e7225070b13d3a976eed8e84a253f65a95967ec165'
PRE_THYRATRON_FORMAL_CHART_MANIFESTS = {
    'function.accepted_polynomial_v1': '3665554755daa788ce174a099444186b8a4bd086fad634655dec344ed4417b1e',
    'function.finite_sum_v1': '273261d0806f9d2e91c00e1d812a8674c4bdef14b7246f75c024afd3507fc1d8',
    'function.fourier_partial_sum_v1': 'd36b9fdd939d820eecc4b650fb6129dd84c7de7e20ad9499a202f376d6f8c04d',
    'function.functional_series_v1': 'd67805c90fd574aeca68606ff725d36ae6fa1ea27c7502b30b7bc62a9eaac79e',
    'function.koren_static_6bx7_v1': '273f4510fc1200f27c12af608edec21457c91e34182775fe83af80e61208a427',
    'function.laplace_rectangular_pulse_v1': '8c96d5bef5ab8cbff14a6b5742cfaac1471a7d5a1b02f407b924b45f3d568571',
    'function.physical_surface_v1': '25305f2c3c8ca93f0bf933f8b443f785a2ccbb35ec5916cf26e3dace08a8c419',
    'function.piecewise_real_v1': '347252f94b1c5a72412a394287e56271f7913b0a308bce3f04960ba8691fa196',
    'function.quantity_pointwise_sum_v1': '5b19966b928af584ca36b4918954bab4c8541feece76b0f965b3665d7f899c49',
    'function.quantity_real_ast_v1': 'e90aa1cf6e6e79ed2d328833cd58d970734f01fdc7ba455bf7ec6ec83a46367c',
    'function.scalar_real_ast_v1': 'fcde0d5c0891d12741453bca4acd62b0eedabe109679ba3e7c4cdabb3115edc3',
    'function.variational_quadratic_v1': '89bad284cae8860bebe9d7a281b7bf3c267b4d3da9fd1854e3d6d34d1758efd6',
    'polynomial.scaled_binary64_v1': 'cc336d505bcfd73def9b0d3218de3ead6585aeac6d1cfcdeb7855e195691b9bc',
}
PRE_THYRATRON_FORMAL_CHART_SELECTOR = (458805, '80261897c86b685565cd68fd5d4e3842967eafd07fc9f116170dd10b5eefd189')
THYRATRON_FORMAL_CHART_TRANSITIONS = {
    'core/python/gxtxt_function_execution_v1.py': ((38116, '77beec9ecf27a6a42d9883a1ce43aea31e78b5ab1f8b6b006d8e15720b473d30'), (38896, '376c553e248b68a954def5b74a9de70f33beceabcd33e4f7d3f85f8ebfcf48cd')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((13091, '083fc0e866efc561b17891a628299161ec4acee434b3d64ae034b888ea41bcfa'), (13422, '5909aee4cf04b58f0f55aa5954e2432ef1b59bf94da5c4c5bec49fc2e68aa4bf')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((23592, 'ecd963950dfcaec9251a1d7358ee16aa30c6d3e9af6becbe5b1f42f51a64d150'), (23878, '30666a9833ec0e0e0951052a61982368a5c0791ca260e83574ed6e5c6047afd5')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((32617, '1b305d63da84c308af5cc7e218ae30da8cfbdcc4dbf2708d86d1daae2e92331f'), (32712, '0f31268d6f5d7c744e70c00a2155121a43b3f5cbec1b995fb99af755b22c1dda')),
    'core/tcl/mathematical_worker_v1.tcl': ((43485, '0e4bd3e3369d8bfafc6a2c1b7a2eb82961be289219612f8a7a34e7dea0edb36b'), (43654, '23e6456b2b022c64412ee784791a37b5bbfb9042c8659e66e9ecf35a0946fba3')),
}
PRE_THYRATRON_CANVAS_CATALOG = 'c44c168f8c072380a16ffb59078c5480b7849bba91e508d4efe7dcc977d3477e'
PRE_THYRATRON_CANVAS_MANIFESTS = {
    'function.accepted_polynomial_v1': '168de8077c101793268d03b8bfd808fd062b45cd03ee4ac777df019c9ddecc16',
    'function.finite_sum_v1': '366da12ea61a30c53f4fa6e9d2ea17473e183781a1f0fdd71414c59a19a29d89',
    'function.fourier_partial_sum_v1': '922c8ead45ae66b585dd768fba701a422db69980f3816c9e54f89caa5d86c1bf',
    'function.functional_series_v1': '440ea3e1463835c2dd78cd03acc8fa8bc9ea58d6350855be1122d227797fece3',
    'function.koren_static_6bx7_v1': '8f2df3c10dedebdfb18feb30745f8ee4dd7de2d4576135b13176f8dba01c52c6',
    'function.laplace_rectangular_pulse_v1': '6703daac85f343fb34436b1725c7a39a2d1fcfa1ea9b218dfe67eb6551efe7cf',
    'function.physical_surface_v1': '2e2e521da0525e12c7ab9a740169d414716ff2057edd27f8861c985485139bf6',
    'function.piecewise_real_v1': '384b6663fec1b39c41577054e0b30ed6bffb99c33c12a77006dbd0175b8b9dfa',
    'function.quantity_pointwise_sum_v1': '8ffb243225a6a3362da120de0ce507c85f9833e104b93467379e6888a4883fe9',
    'function.quantity_real_ast_v1': 'c50ccd138961a2ac79a9eaddb2a296a76eadc9f0dedd9b6648a67edfd99f88f2',
    'function.scalar_real_ast_v1': '84ec2d19a5d3563ace8ae1205866aab41c17748ba67edc945051614dfde7041c',
    'function.variational_quadratic_v1': '6874380b09ac958b4201f2155231455de4db6c6ec07fc4e9b7558e9fe6d32309',
    'polynomial.scaled_binary64_v1': '552f0ad97090ad9fb21d2f4ad421720d5ec84f02f2dae1b4f9e7b59748965a55',
    'thyratron.ge_2d21_formal_v1': 'd3d259707b6eee119147a65c3116944daf188defa90b7e7591101742e833e0fd',
}
PRE_THYRATRON_CANVAS_SELECTOR = (472460, 'aab2b82c8bbf217921243f3507db2eb6302db35f1b5165beb54b1c3bb8105e9b')
THYRATRON_CANVAS_TRANSITIONS = {
    'core/tcl/mathematical_canvas_v1.tcl': ((41175, '49a27bb629b945db7631c95d3ba8f7dfa9b924a419d46fd03cabd490163b7427'), (41856, '02ad762185626c4d2c9e1be962cac7692d3e495b818f69f3654938656fa56de1')),
}
PRE_THYRATRON_CREATION_CATALOG = '1110eb58bafcf92474ff8bad982aac6d0f62d5c54f0f1f164ed58ba391df4b9e'
PRE_THYRATRON_CREATION_MANIFESTS = {
    'function.accepted_polynomial_v1': 'f9b538ace5b3848e8fb1f0feb69fa513d180a92c8e31bd5aab850de12c0571db',
    'function.finite_sum_v1': 'e2ead9d0523041b2f81f1dd19cd8217002331526da899cea015442b3c93bd57e',
    'function.fourier_partial_sum_v1': 'd7115551035f7aaedcb2483f0cd33e713074d8f7ff7db7c5a3f92cc260efee0d',
    'function.functional_series_v1': '05b309dbe50cd6c0ed8786f18daab02b567bdf85f297f200e484acc1aad6b7db',
    'function.koren_static_6bx7_v1': 'b599ff7548e26d1d442d7740238b9f97573e0280a0c27bfc933052065448e5b7',
    'function.laplace_rectangular_pulse_v1': 'ad30e7c4322b382612125c44f0671390c314a40ae50ca55f13d9df69da871991',
    'function.physical_surface_v1': 'cae7d3b41ab9bd7a970170e8bd4d892625ee152b4a5671bb1a704b8ab4246542',
    'function.piecewise_real_v1': '04ca624e895fcc88d25bc3bdd616f45be7e8e4f2b73108e8c540a2c46586fd5e',
    'function.quantity_pointwise_sum_v1': 'e074466ad277b6fadd1e2d36f0e0285dead371dfddb6c91c7b5fd1307da23138',
    'function.quantity_real_ast_v1': 'fc62551d57665f588be82374dfdf6f53b7c60cdaa49c189fa0366912d5d0d13c',
    'function.scalar_real_ast_v1': 'cca1ed939e035302360d30f2ec1a08c5d51d01c5646e7207a7db2fb1d08d4e94',
    'function.variational_quadratic_v1': '32e2437169ebe505a70be51e1accb18504ca830509dacd303aa640999be632e4',
    'polynomial.scaled_binary64_v1': 'c4ff58e920e1a58bc096955a6d21f883e2b266c087bbbc24a3a33fa09093927a',
    'thyratron.ge_2d21_formal_v1': '28fb9cbe6159f544c106288451ff3361a8a9d1576f7230a3611382ec76e680e7',
}
PRE_THYRATRON_CREATION_SELECTOR = (475890, '72a08a069a8ade18baf9997355b0daca9e5065b020e5cc159e07a37d894b8010')
THYRATRON_CREATION_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9599, '939f4d905b38d149d21e50a454cfe9edd4e0dd28ab702fb1b0947ef7a224632d'), (9877, '8dd23c7a1a0940bf688b2064ea465a8d405e4816ec57ed86ccfd38aa8fb6452c')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9599, '939f4d905b38d149d21e50a454cfe9edd4e0dd28ab702fb1b0947ef7a224632d'), (9877, '8dd23c7a1a0940bf688b2064ea465a8d405e4816ec57ed86ccfd38aa8fb6452c')),
}
PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG = '249666b09b442ef1324081737d87017133b855e5a037ecebacaf5084b8de8cfb'
PRE_FUNCTION_VIEWER_LATEX_COPY_MANIFESTS = {
    'function.accepted_polynomial_v1': '317ae99e3dfafb79a8f72a3d13d7773ae87dfaba64176dd7cc1b0c7a9acf5c63',
    'function.finite_sum_v1': '9fe0430cf5dad985ebfe9579da1ad94c1c3db69a232c3f3aa504f3edbe68cbb5',
    'function.fourier_partial_sum_v1': '4aa87eaddefeb40dcb268bf0db9d474f676ee5283deb1ee004fd9de41a19e293',
    'function.functional_series_v1': '1d31eab04308000149cf8af128c0b1081bba8bf9431a139dd5172934e78cfe9c',
    'function.koren_static_6bx7_v1': '85964fc7f59be37a7e53c9ccd36674aad29a91e69f3e491c830d1e4c51b73d7a',
    'function.laplace_rectangular_pulse_v1': '0b36c949796851d4745a3b671618132923ab00fc5591a835b6d97bff0347c9d9',
    'function.physical_surface_v1': 'ef11d0e460805896fed1763f1fb47bee07754c8f733612e245c64e4ac94d73fc',
    'function.piecewise_real_v1': '41f14e54fe5042f7151dd47437ad0221288b8404efd4a9455da02396a70ee25e',
    'function.quantity_pointwise_sum_v1': '66513f4ed874ac4472069aeeead2b3de1bd19a04f6f6787f732f32fe70c40bc9',
    'function.quantity_real_ast_v1': 'e952071f01545a5e5a6b58a2a633067b6b009d0504b204d6428b03dcd1ce9821',
    'function.scalar_real_ast_v1': 'fc60f1454d3a1421fba2c5d41a66aa94c6a87e42fcb8856cdca4760116f6722d',
    'function.variational_quadratic_v1': 'ad262633817e83f56cfb0386c448114cf6c76fbc9c905bddc3d86ee57434bf8f',
    'polynomial.scaled_binary64_v1': 'c4436ec2342480607158f996e2f954997b9b6cd7bd52d20e05101cfd2e417baa',
    'thyratron.ge_2d21_formal_v1': 'ca25ad93800f12e4269efa6e9ce301309e51df53d4ae4f59d58014c0bf733457',
}
PRE_FUNCTION_VIEWER_LATEX_COPY_SELECTOR = (479295, 'd6243d163ce713fc441c9e4f76133225f3b1bb512a830f70b0f0887769dd45ce')
FUNCTION_VIEWER_LATEX_COPY_TRANSITIONS = {
    'core/tcl/mathematical_function_viewer_v1.tcl': ((19059, '58e46e7b9358aac00e5591a092be416f110d08b685b69ad039d3a3e46797313a'), (19231, 'ded12a829d960039dd893157832eee6432bc98138581f8adbda927588d1f62dc')),
}
PRE_MATH_WORKSPACE_TRANSITION_CATALOG = '190b17f3025bcda1beeb447990ee1d8f56b8d219000539d428cd6cc6b2a02061'
PRE_MATH_WORKSPACE_TRANSITION_MANIFESTS = {
    'function.accepted_polynomial_v1': '22ae0c4277da7ca26e9422697eb25099ff75b7be0e49b34ed1a3ce1228d92182',
    'function.finite_sum_v1': 'b789fb5408e8b152cd92044aa2fecbf4c411382a87af85de239690dc467d0af8',
    'function.fourier_partial_sum_v1': 'bbcfc0c6155ec1f01fb19ec8ddd7a024f5621e1b85390fb8743f784d329db0f3',
    'function.functional_series_v1': 'c92f90e18588c901af4e1e870590be5c315d3573ed5943ed30cf676ae0d36380',
    'function.koren_static_6bx7_v1': '7ff804cce1e6da99cba1377db9f3528d6c8a6784418ab9cfb5dce5aa3c777cb7',
    'function.laplace_rectangular_pulse_v1': '08cbe345610f9f7870b4ab18cdd2a21cc643b614a7a71c20c4908f9f60c09c0b',
    'function.physical_surface_v1': 'c7d3f5257b0ac3e7f31e768bc2f926a95c6aab28bc4cb3d0aa46bf765b6ad4f5',
    'function.piecewise_real_v1': '5d3cdd55d5254b3de8a73833385e59bdf9b7df28b10efc562d5e6cb061efe4a3',
    'function.quantity_pointwise_sum_v1': '10efa6c217b209ceecb5ceab5d29e1da9dfc832e28649ef94446b6a5de6334b6',
    'function.quantity_real_ast_v1': '898f23ec3917304821a700ec86adb5bb1f51f2e0cc030f1f8a7bc8a5864eb23a',
    'function.scalar_real_ast_v1': '6c42a207528850e401b2d1fadc0f0868f73f40abbcbd5dd397da884dd0526f92',
    'function.variational_quadratic_v1': 'b6bf7f07421049df229fcbafeef2a0d289ccc887a5327dcadc1c19d4ce093d58',
    'polynomial.scaled_binary64_v1': 'd3bf0c0d3c39cc5a7d6b8ec25e67d21c78a8c59886fa2f4c358195d04d71a5b9',
    'thyratron.ge_2d21_formal_v1': '546d52f5a54e6be3abd0ef4ef81b149bcdda7988f3fc7e9b16d4326af2a528f3',
}
PRE_MATH_WORKSPACE_TRANSITION_SELECTOR = (482656, '723c6b923ba15480796547c3677aef73e3a89f33d3bc61e914f54c9f288d8987')
MATH_WORKSPACE_TRANSITION_TRANSITIONS = {
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((32321, 'd545941422c5a9fa7c4ab705a56ecfeb87ac07755283a96b23f02fc54c1a50df'), (33379, '25c946f2b52d91d7ca48312062af1e6fd95c16a6424ff77b3e505ca064437849')),
    'core/tcl/session_workspace_gui_host.tcl': ((35521, '9cafb81f999a87e2aa5a7326caa12f22cd27c4b144d2431a3939d47670c84e14'), (36208, 'e8bcf835cf9561b187ae2840e2be7fb38004dc8ad88b80f4950319ac23fa556b')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9877, '8dd23c7a1a0940bf688b2064ea465a8d405e4816ec57ed86ccfd38aa8fb6452c'), (9877, '4a514a48aa7b6f536bf8140e1cf22e321505f63d979333d8df57495d3eea6a56')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9877, '8dd23c7a1a0940bf688b2064ea465a8d405e4816ec57ed86ccfd38aa8fb6452c'), (9877, '4a514a48aa7b6f536bf8140e1cf22e321505f63d979333d8df57495d3eea6a56')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.script_bridge_policy.json': ((73013, '288a5ced87914319c4bf3f92174fa3fed0dd179c9466777b707cd4c07b4538be'), (91433, '281180b4462a2a24cc1fa855f60e9088681cfb1c2e2aaba3ef49ddbdbcd23caa')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.tcl': ((13752, '1ac8f0df3f2f142674ab3163150b6d03b08f51aa783dfc51be1802a721b686b8'), (13700, '7c2b54b5a6bbf94c2590dd1041b83738ed40693caca9cf69d0bb059efdf52dd5')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_model_tk.tcl': ((63857, '940c54b4387ea463a2d4a7fda56bf634e2a4d331ba8a40d3c13a28b07954eac5'), (63510, '56f76f55621f6b52740e2abce2c44b23dd06bdf5dcc33806874baa9d78c23bbe')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_notebook_tk.tcl': ((19045, '26efd208d237886862e497ab8a2ac4697f793e232757782e2b67e62a52ae05a7'), (19992, 'acfbedfab3108a243e0f5a4bc058023a622921eccd4bb2e66449f47af7e883ef')),
}
PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG = '79d56d4b69c3bd7b90066b15c858def59ef9e78a33276371fc7270fc9a7aa2b8'
PRE_JOB05_POLYNOMIAL_EXECUTION_MANIFESTS = {
    'function.accepted_polynomial_v1': 'c4c3d3fab282222d3a7e58f188b4840985c17f57a847c3339ae5f2b6964d6205',
    'function.finite_sum_v1': 'ca87a6542cf5fac3e7bcebad2fcdfa6ecbfc7067d6070d00c3aa001e30cd2840',
    'function.fourier_partial_sum_v1': '297b9da43d4374384031a54333c7102e9eded08dfe487a42cafd887203ac4e63',
    'function.functional_series_v1': '9e6b3213b7ba0420f88c28db6296efc31cb7ad69e6de549daf4a7f96f291872f',
    'function.koren_static_6bx7_v1': 'b349c78274da6447359763f584d34aea20fd9ca5d0d02a25dcc932b7ff259f15',
    'function.laplace_rectangular_pulse_v1': 'bb54294cd9579dfb0ae0158bf78a462f52a25c1d890065497a399fe3587f8e80',
    'function.physical_surface_v1': '3466a12e71b9037424808c1aaea36e64b5c6469d981a83759731ba6a9979c2bf',
    'function.piecewise_real_v1': 'ebe7f51f3f5564467425d8973d0e64eb7026f8c00023e3462843deba9f19092e',
    'function.quantity_pointwise_sum_v1': 'c93e758b488b90e58718b5fbc52efd6c95280c601377c57812dd0feb5e25742c',
    'function.quantity_real_ast_v1': 'c081ad5f6a179307de540131bd7d68f38549fab831d33458282c4d1c953448bc',
    'function.scalar_real_ast_v1': 'a85b30ea70e133413c52c41b06bd955af3a0e6fc1e129de90fae36f2c66cedf2',
    'function.variational_quadratic_v1': '7f24e1ee43b83644640cb23d83070ff12ebb8a74295d73f037eec839912a8896',
    'polynomial.scaled_binary64_v1': '0d8b833d0caf10266c6b5fd5e33718994be1393ebec00d7420b0656612c1ba27',
    'thyratron.ge_2d21_formal_v1': 'cae1740c10a6cb52a7e85c747a06414b76a4551280eba89f6e4d375efd96331b',
}
PRE_JOB05_POLYNOMIAL_EXECUTION_SELECTOR = (487643, '8e2303170eb22349db00ecb0347d9d08f63b8ce567bf26781e23db0817eed843')
JOB05_POLYNOMIAL_EXECUTION_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((40872, 'ae45e4743edbec30cee0bdcf26128ca7c1840ec87b147ffcdcd082c58a14da20'), (41899, '1c48675504b3c4498c43d8c48bc1ac2e2d31263f72d36bcba4134f21375f4a22')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((39346, '4785a29770bf9130286db669f48839f2504e067d3e9704c1b858e471b8943e1a'), (46914, '0b39fc901e6e7be6b7815b56b28e2e9c01c88c4c55b45b86d87e99aadb3f5d00')),
}
PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG = '140ebe24a998f312266b40625e49342fb0a9aebd6e9e9c0d7816546044b6281a'
PRE_RETAINED_SCHEMA_SNAPSHOT_MANIFESTS = {
    'function.accepted_polynomial_v1': 'b48916c0ec793083bf5fe22c57ce4118900c171aef6f7611f14ecf82a641ff71',
    'function.finite_sum_v1': 'e3b538abf195a378a212b0856bb09ff61cc07c64e2b5679ba12a265929cdb7a7',
    'function.fourier_partial_sum_v1': '23d7a2a25e24d1f2416ce7d1e77410c13532260b9dedb45f16f9bcd3e3a3e044',
    'function.functional_series_v1': '368d52f6b40409b5e0e8cdbc3382ce9304eac596a72a0719b9498064b93ce6be',
    'function.koren_static_6bx7_v1': 'da2fc07a575658d19786fdb146890c868c8754009fcf1e31eee7fcc67689e2a8',
    'function.laplace_rectangular_pulse_v1': '236b285ac68725bf21dfac631e26b12ce5ee7564ec56a37efd7600185ef9be24',
    'function.physical_surface_v1': 'ab4a869caeca7ee3eda8ce553fa75520c1edcb060c25534e20e384b9e46e0620',
    'function.piecewise_real_v1': '7278ea0a15dc8e36cc24baedc5745f456fb3a6268470f0558ea803448016f22a',
    'function.quantity_pointwise_sum_v1': '554fc9969a06ec319438405af7d5209dfa1494ccc959466f86578bfaf33aa965',
    'function.quantity_real_ast_v1': '9945679658ebcc894ce4000d19be27d99a8fc0516a271411af47c1ab33200926',
    'function.scalar_real_ast_v1': '4452872e3c4ba49707f4e1ec5afce4b6b4afbad87333add9982dc9fdb00f20ba',
    'function.variational_quadratic_v1': 'b77667eb4638ca03845988d21ac3ba41895b8ba3ada05ac538e28c94252e75fa',
    'polynomial.scaled_binary64_v1': 'f910f58899a098600b2f02fdd45fe6d1b248b0463dbe7cfd69abb4d522095a2f',
    'thyratron.ge_2d21_formal_v1': '514bba1512350312b9b2ff11f444d84f2c6592f03de6dcc42ac2e7dff56fce99',
}
PRE_RETAINED_SCHEMA_SNAPSHOT_SELECTOR = (491208, '529aa77b1730d0a63b52d03e202497cea55542c761b7a7fd76a9ad255b1784e0')
RETAINED_SCHEMA_SNAPSHOT_TRANSITIONS = {
    'core/python/gxtxt_retained_model_execution_v1.py': ((46914, '0b39fc901e6e7be6b7815b56b28e2e9c01c88c4c55b45b86d87e99aadb3f5d00'), (47472, 'c5ecbf37c7f70d8c25ec18967984158702d7daeaae46ad8efa8488bda4f4738c')),
}
PRE_ALGEBRA_OPERAND_REVISION_CATALOG = 'de401de356fd1f9d924610f8245e49d869817784e8b9f10a72d7ace48d25a51b'
PRE_ALGEBRA_OPERAND_REVISION_MANIFESTS = {
    'function.accepted_polynomial_v1': '98fa9bd58c3f7d8ea0fa7ce61edd5dd02d44bfa86b478e7ceea6a85610863d55',
    'function.finite_sum_v1': '2499d7e15a9f09ec1395870d0306d4e4c66cac4e42c25b2707a8cc6592247650',
    'function.fourier_partial_sum_v1': '41337b66bbe23f86ac8acd8c2c3d6e0a5836ecc201db51ca9a23fff1cc4b8bd4',
    'function.functional_series_v1': 'daf65fd1ddee5d3fb0e37e9ece7a6f71aa9dc21cb5f71e69bbd77fa8f3a98759',
    'function.koren_static_6bx7_v1': '4e7928a8baf627fb038de4195ec0ccf71955e7cd7bd35b4554368fdc0e5b7856',
    'function.laplace_rectangular_pulse_v1': 'f1da803da81978dbeebb75e497138d1daff3283e4ef5585d2151b2928644dbe1',
    'function.physical_surface_v1': 'e2a8e577e3d3e52296addd373e3e71fc40709545011c59e5490cffea2b1cd351',
    'function.piecewise_real_v1': 'ab4c57fa7581a02a636bfaa576b7fbc2f4ffea74b827c148c9687c57061b503c',
    'function.quantity_pointwise_sum_v1': 'd2b7750d7716aa77b206abc4154e4f6f8842dac569e862ad734ef06c7e3b8900',
    'function.quantity_real_ast_v1': '415837bf118731dd162865cf2f9cd8bbb0e53d4b67318a7b052c148339cd1c1f',
    'function.scalar_real_ast_v1': '0198c5bd70cade288dd9f418a6179e94439d983d2448837da9bde24e475f1aee',
    'function.variational_quadratic_v1': '4d0666375a4dbba3515a08585f10eecd378994d0269ab8b694e61b2874f3ff99',
    'polynomial.scaled_binary64_v1': '8e43037fe8580b07c86b53fc77f28e82a65eec2b0af360068a212f03f2f23da3',
    'thyratron.ge_2d21_formal_v1': 'c0004eb7ddf40058e6f6cdf1e33cb89d0d8e2b0a568c3d2ffdf7ecb26bc65228',
}
PRE_ALGEBRA_OPERAND_REVISION_SELECTOR = (494527, 'cd3e42f6d355d3a27add7740cc50a00d709b4fbc131be2af66557c4073bb3cfa')
ALGEBRA_OPERAND_REVISION_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((41899, '1c48675504b3c4498c43d8c48bc1ac2e2d31263f72d36bcba4134f21375f4a22'), (41947, 'fbf5f207f6241d44f01b19d9389da9e1c3f8956cd64f1b7383fef3a3838f36a8')),
}
PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG = 'a51a7c2e4ffbfb92805eb5b0f7eabddc144e5bd78b4e5824f2cff7b74673cc82'
PRE_ALGEBRA_PUBLICATION_GUIDE_MANIFESTS = {
    'function.accepted_polynomial_v1': 'c8050351ea857acef9a914162d2247b0ee104969c58d79bb8faad2ed9551d30a',
    'function.finite_sum_v1': '44053e464dff660b98fd061b12d8d8d7ba1fe879aebf4b102de75b8825ae5b29',
    'function.fourier_partial_sum_v1': '8e0cb84d13879f5abc539efb636d2233e639ac9ec7015cafd0011624e83aeb73',
    'function.functional_series_v1': 'e07ca4a607d7ef6ec34b121342107cf6f7637c1eccb4ef67b685e8869ac8cf9f',
    'function.koren_static_6bx7_v1': '77c6548a665ae7b61ae6d70fd25d5d1ef86b1212a13d262765cedef6ea1a3376',
    'function.laplace_rectangular_pulse_v1': '113c6e4d3db4a8dd4900a104de7f0a6e04500506035f1c47f07d35b8d0844a15',
    'function.physical_surface_v1': 'b9ea40c6fb3597e6aa92fc0f197b5f9a239f0cff4c0eecb6a5273b81067710c3',
    'function.piecewise_real_v1': '8e738fa09413bcdea0527aeaefd0c187a5e5ab2d9a8ed631cd08e70fda734ecf',
    'function.quantity_pointwise_sum_v1': 'd4b827f2858dc45b3562f6c0b3711f7f8ad0c475b7d205e44cb7fb336a56a30e',
    'function.quantity_real_ast_v1': '178f87be64d5c64da28cc36d34abbebf4a4804ba3f03a705238a08933f8e79ec',
    'function.scalar_real_ast_v1': '673fe6e1f8ebbb421f2488c6a3d81d7052ff068de19366d26d6e692720f96fd2',
    'function.variational_quadratic_v1': 'd348814aa0037857c090f8447658b48fff06fd607be28993022a463b1daa6ec9',
    'polynomial.scaled_binary64_v1': 'c0999ff200c34d009fd43c67c810c33f8801a9bb5a989290f479e894487be10b',
    'thyratron.ge_2d21_formal_v1': '9f62841511a5c19cc64eb5d7ccd53469207bdaa75aeefb4f64b57d0f786f39fa',
}
PRE_ALGEBRA_PUBLICATION_GUIDE_SELECTOR = (497846, '386447b7e457035ce3ad186b341ac6162c8f78b8f30e2e848cea4526e02926ac')
ALGEBRA_PUBLICATION_GUIDE_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9877, '4a514a48aa7b6f536bf8140e1cf22e321505f63d979333d8df57495d3eea6a56'), (9877, '1d272174d957062b407aa3ee4ccf40d2e4c05bc5da198ebf5e8c772b09ea34a7')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9877, '4a514a48aa7b6f536bf8140e1cf22e321505f63d979333d8df57495d3eea6a56'), (9877, '1d272174d957062b407aa3ee4ccf40d2e4c05bc5da198ebf5e8c772b09ea34a7')),
}
PRE_RETAINED_FUNCTION_GRAPH_CATALOG = '7785e65688a8103ef6183e95552c0ee0ec47fa6886ae8420832663d1ff03212a'
PRE_RETAINED_FUNCTION_GRAPH_MANIFESTS = {
    'function.accepted_polynomial_v1': '185b991a9998e2f7ab7662b8e833947f842294c962ee8d7d7de2688af3e3692c',
    'function.finite_sum_v1': 'ac54f301045a5ed24a94979688d7c9735bef16298fc60f922ce51de7ce9526e0',
    'function.fourier_partial_sum_v1': 'ff422ca364a6f800b608f9ef17e43ca43eba801a4f483018edb93fe2a71e4365',
    'function.functional_series_v1': 'ee1bd3d7b3ca83253c37e2eaf94a6b855f392d2914cfcfe9199c01d6f57aa0d0',
    'function.koren_static_6bx7_v1': 'd97558d3feb54dabaab6db3ac522f284ff78ba217f7a3f0c3d73ecd444fe300b',
    'function.laplace_rectangular_pulse_v1': 'dfc1446eb198127d1c53c6e8f88cd06bd191998af5d56793e7c15b45d932c739',
    'function.physical_surface_v1': '1bc03ccb4e9e29e62bcad31f48f6937d3baf3eed320c34af2adebf4d24b7bb36',
    'function.piecewise_real_v1': 'f426e8d76c9875db645a6d622e1e3bab67dab5928f5d0e5efa8066fa9e30bfac',
    'function.quantity_pointwise_sum_v1': '4b8129431d584611041d086ea7b1b0e26932c5fb909ec0217630461c6b8e0e84',
    'function.quantity_real_ast_v1': '8ddaf54c99d3316c4bcd7e6f5dad198e0004fb869286b0d5d6408c17866127d2',
    'function.scalar_real_ast_v1': 'd49ca4a67e05e7a8bdfbd3ecf8886bd547f48a882dfd17267c046ab7b665278d',
    'function.variational_quadratic_v1': 'f4b3fbcddc91d47ccd1b62daf20010fa9964a69b5fa2a965490aabcc845a80ad',
    'polynomial.scaled_binary64_v1': '0b3ee7b8d757bb0f2bf4bf49dfb5085fee065150d1d35186787979f72f5d42c5',
    'thyratron.ge_2d21_formal_v1': 'ecaf46bab26b6222e47de3170430b8118bc0a6be257ec06c2b5219f749b9cfab',
}
PRE_RETAINED_FUNCTION_GRAPH_SELECTOR = (501416, '887c0bc8c67fa8bbf5a5fecd38961a86af1f8baf5045f827e91f6582fd401cec')
RETAINED_FUNCTION_GRAPH_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9877, '1d272174d957062b407aa3ee4ccf40d2e4c05bc5da198ebf5e8c772b09ea34a7'), (9877, 'b0ee80c896f0fd9a921d355c806fd51c2cb789ce5c7ac01f21fe51d38ea1f2ed')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9877, '1d272174d957062b407aa3ee4ccf40d2e4c05bc5da198ebf5e8c772b09ea34a7'), (9877, 'b0ee80c896f0fd9a921d355c806fd51c2cb789ce5c7ac01f21fe51d38ea1f2ed')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((57513, 'e8c5e5afda73353855be2ac6f9d864208416e739d1b2477adb95ce22f8cc21c5'), (57951, 'a39da366a5a6d35679e604cfa90264eebe62c4a5ad8de58513025c395068f0af')),
}
PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG = '37765a6c203824e983002747c329ac5fb76b3a749e5ca25a6790268fe4a578d2'
PRE_FUNCTION_READINESS_DIAGNOSTIC_MANIFESTS = {
    'function.accepted_polynomial_v1': 'a14b954c4eb75194de134358d7fc9bdee9b3ff57794aa333599acb36b26fc026',
    'function.finite_sum_v1': 'd6fec60310ecad7f96b0b8a986d0bb64af44e276e524f38fc3798a102442fab3',
    'function.fourier_partial_sum_v1': '4a63ed80bc15913318939f0ce9ded0bde89d933e4cd4bc9eee25618648be1102',
    'function.functional_series_v1': '08395323f91c122de0582c022d55b1a7861e95e628751ac6d62c757a13ce3cab',
    'function.koren_static_6bx7_v1': '8fdab8564068bb14588589ce8462a8d243ae9b1137accae8ede8f4a55b8daf06',
    'function.laplace_rectangular_pulse_v1': '6de7e12eab16892c8d910da3e76a95466296ffc794223022cc75baf45a907b99',
    'function.physical_surface_v1': '6b9e7ba6ac5693fadccf25148c7711a16f86b4e018f8b6e30b8130dae1d91634',
    'function.piecewise_real_v1': 'de497c40f359a21fee98311a5f5d78fc19ace0b3533836331e5b1c1c63e20db3',
    'function.quantity_pointwise_sum_v1': '08068ef1e9177ca909ca58a91e819355b553c7012cdf036dbf8a5a0a6975b77e',
    'function.quantity_real_ast_v1': '3f684e5814647c7e403c4d6860b0da5375b7a95418e209189fef07513108967b',
    'function.scalar_real_ast_v1': '162471ffbffb279fa6265033d3126bd9fdaef5b9d4e5c7b41c7ce25e45246a12',
    'function.variational_quadratic_v1': '29cf464ffd0ae1892a2e56c72a55dc30966994b604078b6127893a3503e8d57b',
    'polynomial.scaled_binary64_v1': 'ad42baa4e7ffe10b12ac419c886efa9c1201f02bd325fbb7f06cd402f65bc703',
    'thyratron.ge_2d21_formal_v1': '9d0ff4415865e58eb42595b682e169a09176beadbb091d6f03abf494129c620e',
}
PRE_FUNCTION_READINESS_DIAGNOSTIC_SELECTOR = (505172, 'f3345074ea89a07ae65e5e19ee576ef6fad40df9192c5c6d89cbea1bfc033147')
FUNCTION_READINESS_DIAGNOSTIC_TRANSITIONS = {
    'core/tcl/mathematical_function_gui_v1.tcl': ((37059, 'bfa7c712e1af3e6cfeff052a45a4f1a602f6b91eca7dba1f9aa274ee41c710a8'), (38669, '6c16bc88d87a993e804b610acb5b4d7167de3eae9c2cb851d2c8ea361ff15595')),
}
PRE_BROWSER_SCIENTIFIC_READ_CATALOG = 'd038c29fc0e8ddb7a2fa9abc953b458379f57b3cafb89edc7b05333aea72ebd6'
PRE_BROWSER_SCIENTIFIC_READ_MANIFESTS = {
    'function.accepted_polynomial_v1': '476e905745187799c613c8a01d27d31ad108902319877a62db66ab469e530492',
    'function.finite_sum_v1': '4f45b863d520916127142a0ec42c942b4351ed6d05e4e699a019dd1802bca9c2',
    'function.fourier_partial_sum_v1': '051d2b01af19eca16b45be52bdaabdef78ca9ddf0843f8ccb954bfd0af43da15',
    'function.functional_series_v1': '206c52f42ab94d5bb6a6f1437382b6b081bcd00b9e5fafbac11060939fefffb8',
    'function.koren_static_6bx7_v1': 'ee9d87cf6c459325b18fa3998c2b7eee863fcc3c6db1defcd5ede839b74742d9',
    'function.laplace_rectangular_pulse_v1': '96080ebd58b29556a0072ad8a447db6d9567625b22855d4ef4b49df746711a71',
    'function.physical_surface_v1': '532349f581e7bbd67a9fd6d0afc67ea70969a6a8432cc030bc546cb5e56f5b7e',
    'function.piecewise_real_v1': '1bcdab3f8f9af5e5acae9725374853c187405b555e88b626c64904651dbdfb2c',
    'function.quantity_pointwise_sum_v1': '85d17465e29bb2350cf61a1be35ae7b455e44eda52fb690366cc42c781779104',
    'function.quantity_real_ast_v1': 'cdbb46c455a638f76a5602f42e615688840b9eceadaedfcd896d36d30026b47e',
    'function.scalar_real_ast_v1': '9405d1028b667c474bee62f521fdd900696bb6d3dc863d233208fa4f2d705acf',
    'function.variational_quadratic_v1': '814b7e1b70a681965622f7b59c0d68fdf158bf22cdbc244a48fccc11f9343bc0',
    'polynomial.scaled_binary64_v1': 'fcb8d9a3c35013d2573a6d3ffcc35c88d90b6bdc89a459ed022dcf9a0ba7cc7a',
    'thyratron.ge_2d21_formal_v1': '137e507df92955ff8b1af71619decd6c515437e24d7d72b8ee4d889b921fb985',
}
PRE_BROWSER_SCIENTIFIC_READ_SELECTOR = (508555, '6721b40ec23a0a492b531a0373a960b803cc433e3b128e340c6db3a55a2516e9')
BROWSER_SCIENTIFIC_READ_TRANSITIONS = {
    'app/gui/dataset_preview_live.tcl': ((87151, '535f33fc8e50e214314f855df8bf5bc3d57ce8d0f561569955e00756be96171f'), (91555, 'daba2a7a01225e9603fa9c8f1bb071ce74228395c4dda90fc44cccc77c169863')),
    'core/tcl/dataset_preview_cache.tcl': ((56853, 'a3685cb7a928723fafbd827a5bbb7d0cb8761a0dddf4fec5d0df9c0bdbdd38d4'), (58245, '21538164631542513a7311ec217084516869715694f678bc6ca7209a179c4a3e')),
    'core/tcl/dataset_scientific_read_state_v1.tcl': ((6277, '260169a3962651c96b5e2c8c27d875b429a6ea2c5918385dbe11f671fc8e522d'), (10672, '76b5a02eeacc8b7d7f22c4bb9eeb9fd08af0ccd0a429d47060d3201507d01c9a')),
}
PRE_DATASET_READ_BUDGET_CATALOG = '7062ae30d8bd6e44a83ba1af569422d36cad1b9e159aa8bc0318a7588250eeea'
PRE_DATASET_READ_BUDGET_MANIFESTS = {
    'function.accepted_polynomial_v1': '2454e471e5f02f31e802d35bcfaa14d07647f3c7f8ef57c09f649fd5ae6b732a',
    'function.finite_sum_v1': 'e56b510bb69ed51b07571e9f3d38e71f130f6aed208fa0625f7be67e8f4ef34f',
    'function.fourier_partial_sum_v1': '95f82abc34c3729075917b5d978007ed44b85398d2e8a6ab280814940afce6d6',
    'function.functional_series_v1': 'e4ff89caae03909f518f3b6dfa41e43a551198c8f624ab5c243d22fb6b4029f5',
    'function.koren_static_6bx7_v1': '7214a6bcd38f6225e60e1d4a8f97b28bd37d96b29d855d9a0121e94b9bf316ac',
    'function.laplace_rectangular_pulse_v1': '194b86465f8e83a8238af08e86b0b4f89ecd399b6df3c42f136c43728e163bc3',
    'function.physical_surface_v1': '5e592b867739deaaebf2a573d606627d2f9456675f1071630e9205b25fc71d85',
    'function.piecewise_real_v1': 'cfca54da0a58ddf11a7600ad01645422e51480791dfaeead7a38b49394359ce6',
    'function.quantity_pointwise_sum_v1': '429bffca4cd3f81ce9cbb01f938dbd8330f9a0009bb6a9d9af3b773e76edae37',
    'function.quantity_real_ast_v1': '5a27f70202cc8973153c68acd922eb6ba8570b50ff93c3d613b04ee966a1fc15',
    'function.scalar_real_ast_v1': '8d8c5af3c517c76d54f94d11f71562529485838ad157e7c786e230953215ea7f',
    'function.variational_quadratic_v1': 'f34a68853c7c11c73e36d2ef5cda700af33de7fa1f3b650de61c04857c0bca3c',
    'polynomial.scaled_binary64_v1': 'd9d60a39d60f9a54bf9765743a078e9eeb4e043e0299ac3efd40950cafe31a89',
    'thyratron.ge_2d21_formal_v1': '094c43b5966f01568cc2d2510dd714e2b50e40022a0b61fe9f53b1d9770516a7',
}
PRE_DATASET_READ_BUDGET_SELECTOR = (512277, '4994d8d6455d08522b1f7632d01c96fdb477df889bc69e6e05ff292c78802461')
DATASET_READ_BUDGET_TRANSITIONS = {
    'core/tcl/dataset_authority_v1.tcl': ((30885, '01254990b59264178c89514cb997d837c0ce2b886470d7e0b3a49b2f95bdaba6'), (31426, '04f63550cd21880e9735478e2a2bb8d1cb97f81200f872b3360f3d66b505973a')),
}
PRE_GROUP_ROW_DRAG_CATALOG = 'fb3936944b540b719bd2b82780f319b575a52ca49169502752e78fb0cbecb4b6'
PRE_GROUP_ROW_DRAG_MANIFESTS = {
    'function.accepted_polynomial_v1': '41366cd5aa04768a5da0045f4a41a5b06cdc8f383f8b40658c65c167591ac566',
    'function.finite_sum_v1': '463232e0f11bc22cf438bce520eb76c5ce075707d7cdb280eaead7d7d6af763e',
    'function.fourier_partial_sum_v1': '439daecfd3d4fdf2a3756bb74b97b73766a8cf3c410088d5a0430b7cd9ffe2ca',
    'function.functional_series_v1': '34cad7cec60523a8af1db734b7454330c93a58fcee323b406d13c46cbf1b0663',
    'function.koren_static_6bx7_v1': '2a9eb8da06e4d844488b5ccadc6abaee029326fb54f0e7e14b91dc388650e82d',
    'function.laplace_rectangular_pulse_v1': '4f272b3a20dfd6828b94e7dafd256aff1a0e5ee748e891056efa8efce109283b',
    'function.physical_surface_v1': '6b83eefc3cd0f426591c9a769cd2c24e0d2ccd27b7f7c40a3e4bfb0c7675609c',
    'function.piecewise_real_v1': '5568991dde53dfcc2d92109f5f175394ef8697d4b2526417bef5827d5d1da732',
    'function.quantity_pointwise_sum_v1': '122ab869bd2f265a6acba263a96031ffeb9ac5b3b4080f3122740201376ede90',
    'function.quantity_real_ast_v1': '960428d56e7e27735bdebe4fba304fdbedcf914a8dcc5657acd860962b5946a1',
    'function.scalar_real_ast_v1': 'd475628d02891f198926e5421cafb60cd716a4409e0340ba02822de295ad8b96',
    'function.variational_quadratic_v1': 'd2124482938ebfb524c39e36b88ca516f8261d043016fe207cae316385f6175b',
    'polynomial.scaled_binary64_v1': 'da37464d608d0f26768a3e45a19c98d26e54fbea54e83aa924dc306eeafd62f1',
    'thyratron.ge_2d21_formal_v1': '31c26a70b2af0ef664a2fa26d66c586e68da55727c05d41894c3526cb2c87298',
}
PRE_GROUP_ROW_DRAG_SELECTOR = (515502, '2814a0dd761d67495d14907b9c509e9d18c89f32fa484204307dfc5fee8ac624')
GROUP_ROW_DRAG_TRANSITIONS = {
    'app/gui/dataset_browser.tcl': ((65114, 'c3de3a75390c3bda3abaa288317773201a29f083619670c985b9a863e8c2c533'), (65603, 'fb532815ff736a55e0647b05acc2856ece3d4b7d0800f1d6a4c7c95626495900')),
}
PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG = '6ee9843b1d4effdab9012802fc244a283aa13c938681f5006e3ed0b5b5d1d258'
PRE_TABLE_PAGES_ON_GROUP_CLICK_MANIFESTS = {
    'function.accepted_polynomial_v1': '29f1531cd711b1b5ea33577a7853e9d9d52496cbdbaeaf41a1b84d4f43d059f6',
    'function.finite_sum_v1': '7d6a59e4813f43371f67d2fee79928b141c0e7a39de735b78795ff5f6943ae7d',
    'function.fourier_partial_sum_v1': '679d665892ebf3e1ffa0de1a3a2835b40e0daf0fed60c33e30ec01c85e0aefba',
    'function.functional_series_v1': '09bde12e97226a10c0e27ab479b9dcd00728087cae35dd127940a7cbd6789ebe',
    'function.koren_static_6bx7_v1': 'dceda8b6644808358c3018b636d1fcd32c1ee62e75a1a9e36134f26bb7cb09c1',
    'function.laplace_rectangular_pulse_v1': '37c904031bc0a4920b3d1df244e5758728e26910a2a23db17ef65d9a4daab2f7',
    'function.physical_surface_v1': '09441b6a9fd57b6c7ea684332fb22b8f2f46c52f46d12236d57393216ff8beb1',
    'function.piecewise_real_v1': 'c6fc72a16ff9c122f6c8a1aaca7e503ff2e6f08968771c427f1611fd99fc0da2',
    'function.quantity_pointwise_sum_v1': 'f0650657c38614802e540f5d286a7636ac9ec472167590a6ba1e4d589bcc19aa',
    'function.quantity_real_ast_v1': '15b7d77ab55fb21bdc8bf94ec89fc19d131d2b8f1362eac465cae69fa7b6b20b',
    'function.scalar_real_ast_v1': '1e612658c2eadd809c10bdd67c797c3e8c09ffa3f402502938494fa0b09f0da1',
    'function.variational_quadratic_v1': 'b89fb658bb4de69750598406a894d3c7c2a85dcdca7c28ea76c1c02570b0c9d4',
    'polynomial.scaled_binary64_v1': 'd6dbd813ade34f44966751c968e278d6c7f9bb3d5b3c3fa7412a0ee898ee6a7a',
    'thyratron.ge_2d21_formal_v1': 'cc44518b9b6e0cc5aa295d9c601e6a1c95a33fee202da6ccea29421e6ab0b79d',
}
PRE_TABLE_PAGES_ON_GROUP_CLICK_SELECTOR = (518606, '63a08da60c9199e9c70bba169e5b507e4957fdc86bda6ec074f84234e0c370a1')
TABLE_PAGES_ON_GROUP_CLICK_TRANSITIONS = {
    'app/gui/dataset_preview_live.tcl': ((91555, 'daba2a7a01225e9603fa9c8f1bb071ce74228395c4dda90fc44cccc77c169863'), (91572, '9d581a4c03c9edabd3aaa534b7a3be5f2345144916d7801fd9ba89e8a1c6fe1e')),
    'app/gui/dataset_preview_sync.tcl': ((16800, '524cb29ace7805ea6f09d2ff4054d91c466160f3a4476c7acb2525658819523f'), (17950, '169936a332ed9cb76dfb3e16d92a68667c56360c969341d38dc3f8497cf18efa')),
    'core/tcl/canonical_dataset_api_v2.tcl': ((71873, 'dc178467478a4341fe14ead1b8c10c742529515c1f89a77f1c0e1a3093b42d1a'), (72018, '6dbc2ed5797b0c0183577a08ff021c3ba648c734cecac047af33d82715ecb44a')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': ((22838, '14dcef6ce2e3c3e4a3f09faf5f2623239274de0fc450bb68d8382a439da2618e'), (24830, '2bb6e193715b2fd6611a4398176816e54e778fba55cce5c8c7b48db0807aed0e')),
    'core/tcl/dataset_preview_paging_v1.tcl': ((18968, 'dd5b3b895a191a7151b30927b5a08ae2e0fbbbe1d343e39838ce76870765fc11'), (22317, '010216b9698f546d46864bf47ac9fc1e554c74287559ca127fc8f6f8b2b9b5fe')),
}
PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG = 'e144f6f438e64adcc76498358d1b89853408ff80631139203394fa1bb482afd8'
PRE_STRUCTURAL_WORKER_OS_MEMORY_MANIFESTS = {
    'function.accepted_polynomial_v1': '50190619e8e493a01c52b9955c1b6c0fa9a5bd93cfd3bbd8102ad1505843e449',
    'function.finite_sum_v1': '95907d7e6e5097930a3736fc85371d72176113de69eb0c1dca48eca4522411cf',
    'function.fourier_partial_sum_v1': '8aa1b2634beb761e8329ef517b32360369e09cf945ebd19e481074108adb4ab1',
    'function.functional_series_v1': '0eb511761afbd30732afdafe256f9d826558eb32703063e7737c18256478254f',
    'function.koren_static_6bx7_v1': '0f40433a145edd93053dbe238b75ccf06ea0ec14e1005af30289a0a7b5b27eb6',
    'function.laplace_rectangular_pulse_v1': 'd5f682906a8f18663ec94b20435488c3582d627ec7694f6eb567c4ebdbf93573',
    'function.physical_surface_v1': '4a520877d547756610517e2a22828eabc8e514928e91e5332e1340c0864dc7a9',
    'function.piecewise_real_v1': 'a8e490592353e51bb387d2c164ee8223a2b5b77527960dccede558e859e152b6',
    'function.quantity_pointwise_sum_v1': '63075eb0749aff846548366fc09e4063c9b4f3744c2da3fb5e0cf9273146fd14',
    'function.quantity_real_ast_v1': '9b27acc339d0d2c9856071000290b1294a649199e3a0f46ace1b5cf0dd0bcf3d',
    'function.scalar_real_ast_v1': 'ebb40f5c4dadaa040609a00126df33e545bf3918f127bb30452cd2ca8ea0215d',
    'function.variational_quadratic_v1': '6bc02b25bc726f9013d098cbc0793615bb1b8bd71fbdded931c80b202c832634',
    'polynomial.scaled_binary64_v1': '360bbdb5575967ae9ae5c175957ba999be0f18fc064e84fff6e005cc991ea26c',
    'thyratron.ge_2d21_formal_v1': '01093f95a8c7e18d901d38fbc82ef6860724caedcc93cdacfab16b53ecff93ba',
}
PRE_STRUCTURAL_WORKER_OS_MEMORY_SELECTOR = (522813, 'ebf2067ab6b478d29ff8a1b4555f155ea2917d6383a153ba13edef3d8d047eeb')
STRUCTURAL_WORKER_OS_MEMORY_TRANSITIONS = {
    'core/python/gxtxt_mathematical_worker_v1.py': ((32712, '0f31268d6f5d7c744e70c00a2155121a43b3f5cbec1b995fb99af755b22c1dda'), (32742, '4afb4306e149a47567c2fafa83e4f13bfb4c5f51ac4fed76d93996fb8d895158')),
}
PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG = '7f6132df7d74d60d3de3c8c9a308334a1e90045f00bfbfc3b7335c8c474b8956'
PRE_DISK_CACHE_UNLIMITED_DEFAULTS_MANIFESTS = {
    'function.accepted_polynomial_v1': 'efbfced9b2b775ad41ae7ac76504a6df28a5608af592a758c0bc781feb95094f',
    'function.finite_sum_v1': 'aaf79c1915ae1cfd1f1f34b7ea12c343f0ab5fe13331c277b47c9a979d86e334',
    'function.fourier_partial_sum_v1': '70edc18a435257e8c6476c1d4a8c07d2005cf2a84f37295adbd0e876ca3f0614',
    'function.functional_series_v1': 'f797435bbe51a7ae7f77521f09c9f36f2242a4c473ac8ae30bad6def3d5704b0',
    'function.koren_static_6bx7_v1': '52e7c06373cab90490a50c26d8b6c2dfe2824089077443e4988abfe1e3926304',
    'function.laplace_rectangular_pulse_v1': 'a742da613f95a1fbd1a1a89a1d7e88b2b551a5a1c71f8075c983e19aa2f9a734',
    'function.physical_surface_v1': '1a3f7da38f5bcb48e3df9004aaf9c3918fd4874284371eadab14a31d82ba0266',
    'function.piecewise_real_v1': '670c31f7cd81c2ea7ddeed4f96a6f8162cfba41f434abfff580723ff06eeecd3',
    'function.quantity_pointwise_sum_v1': '27438ea5d6d0534c043fc0a3e666a58c0067bddcfca49f96d16c637b6b96e2eb',
    'function.quantity_real_ast_v1': '06202fea1d12464b02c888e072277f8b87c59d06428fa1aabbcd55a6b11c9a22',
    'function.scalar_real_ast_v1': '373ba6fc215c87a8a4c917e84bf00c3f7171c7bcd03acff04008e55e2c28734d',
    'function.variational_quadratic_v1': '0530f9324d5a56cc806425971f0427fbbcf957b1e58f31e67f25469f145cde62',
    'polynomial.scaled_binary64_v1': '9e64e5e3cbe1717a01e3724a3df091faf8426508e1843b19bb62ad732603ab2f',
    'thyratron.ge_2d21_formal_v1': '9f0dca84e6c60fcd99836c7ec55f42a5eff1629bd5d6f7ea4b4cb5e5c494be45',
}
PRE_DISK_CACHE_UNLIMITED_DEFAULTS_SELECTOR = (526232, '6af3d02b2a1638e2695816a771905bbfe94681f25852714e8f78056fc9b85ee3')
DISK_CACHE_UNLIMITED_DEFAULTS_TRANSITIONS = {
    'app/gui/cache_storage_panel.tcl': ((10524, 'c50ed2e0d1ff747c55db334369ef01e0a2b10d9c55a899afd2c5aff8c73bcaf6'), (11670, '5c390be84804b9373efaf81b3800cdf92b4424c2e87da41e2297336d9759deaa')),
    'app/gui/session_preview_cache_page.tcl': ((3603, 'c9bf8e7233c3273535c828bbad790f5e969f76e6a70950a21095a437f8ca1314'), (3735, '937ed9d8cd38f6283d7258b4ee561bf10f8393cd95248d160add5fe94a9151a3')),
    'core/python/gxtxt_resource_manager.py': ((61838, '1e1d8d3bee70372ac4e1101ab168dd9222e19563f0fea86aa3cce2e97af30fed'), (62016, 'f7d65b970dc2688caf35bd950079bf41dc16e653020c5a2e58a5daa321ce799a')),
    'core/python/gxtxt_resource_manager.script_bridge_policy.json': ((18999, 'f2b187b734a5c9497d249ff11bdd4f74d63f40114ff7de1c7fd95fa3912dabaf'), (25346, '00e209fa55aa869c0bdf8d482a47ece2a37e1dc146689442194b95068d0862f3')),
    'core/tcl/configuration_api_v1.script_bridge_policy.json': ((10948, 'f0b1d5d8d03986cc046c018a94996ef2a603ebfaaa1e35b2109bdbdea6098824'), (15538, '166fe130f12c8a6f6a22e5837856afccf16ffaa163bdf624c1aa81d66f50691d')),
    'core/tcl/configuration_api_v1.tcl': ((35029, 'e407a940bcde6fe8aaaba59a31fbcece9c4d95000cbff8c24f5ffef141c0c1b4'), (35125, '90ec8e51a6fb1d8023171499a1b9a9f022e26922b4ec15a3e99837ea61c9d89b')),
    'core/tcl/dataset_preview_cache.tcl': ((58245, '21538164631542513a7311ec217084516869715694f678bc6ca7209a179c4a3e'), (58327, '212f0127238189e4d52b3ce3e15917cac6ff023c80a16d23e21b3279612c6115')),
    'core/tcl/module_api_v1.script_bridge_policy.json': ((4602, '54b3579fe988a4b8809e5d938f79e901650f3bcecdc7c86c5c05bea5f214346e'), (7217, 'e2571dc93d534e39e4e9e031806ae2d61047b573f25cc033c4bd38be99218031')),
}
PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG = '280b72b2d212c14208904d992df130f064f02664a606bf46a75c4d516bebac8c'
PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_MANIFESTS = {
    'function.accepted_polynomial_v1': 'c274e581685815950be99f5dfd4456930797670981eb04a7f51c0072c822a44c',
    'function.finite_sum_v1': 'd08e1dd3d190117292cc772c0ca213184ae66c3b8af8cec677805886b74ffc4b',
    'function.fourier_partial_sum_v1': '62234e58ea89265d40e8f0e8fc590a2aa5172887258a41b2edbdd9a057265d31',
    'function.functional_series_v1': '09b0d947833d161ce00220c66fe284d1ae421e288e845c647028238fdd73efb3',
    'function.koren_static_6bx7_v1': '62b17822512282f316bdad14343a049dc96c4c660710ca14cd0df812a52ca854',
    'function.laplace_rectangular_pulse_v1': 'ff6cd325c98ee24ab8846dd6a8e753a71744810e21e126191c9f5bab5565b52b',
    'function.physical_surface_v1': 'fd17d6d9d544906184abd299d55df7af15bfba155e58fc3293bdc81a81cd2cad',
    'function.piecewise_real_v1': '0ef4185c82cac7a19773beb10733b666c051aa30dd5fa111efa55e64b524ad17',
    'function.quantity_pointwise_sum_v1': 'a882646c2737421206d1d901fd64d1bd7fb79e14ed8004b3be314705a353f012',
    'function.quantity_real_ast_v1': '962fd0065a36fc934a795b2fc6f55d50af10af06fe8afb046ed1a570bf68ea89',
    'function.scalar_real_ast_v1': '4f303da87dc07cf27d4d4fbcccbb557382c84a6b90b650b9ae0d090019405641',
    'function.variational_quadratic_v1': 'c534931c7fc20df963ecae6eb8eb1cc74b867f8ea5a2ffdf56af13ed02342eb9',
    'polynomial.scaled_binary64_v1': '3042c5ff387f502ed893906c6c5ff4a9f70538388274ff1c8f6337fdb664e640',
    'thyratron.ge_2d21_formal_v1': '2712150095c707e27f83cf08c929b64ae45a0ed6c3dc087f7a6bfab52c692226',
}
PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_SELECTOR = (531134, '8e13920dadeb74a44ecfa6957f73d551d034148b8d51395ce761d34db4838f53')
PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_TRANSITIONS = {
    'core/python/gxtxt_script_bridge_server.py': ((72072, '9385f56f62867ad45c71c7e5b93a3fdd2c89ca4567ddb86ebb9dcb7ab9fdb8ff'), (74295, 'd93ddfef4264143622eb3696171670cae76252aa447076ed55a5d7cef66a5cea')),
    'core/python/script_api_preflight.py': ((2154, '79db5889ffc8d8ced661eb1924d52560c4f411bab8aa5d545a2220d6ae1da3c9'), (2732, '5a1995f79e61bf5638f193def233e1252d951b831151f9e36381768ac76fc810')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((22089, '4529abedc8a5caeca276e7828ea464019a8a00475b7e5a7be5054019ddf0eb4c'), (22825, '7aed383eb16d32827da88994311db1f17ab264bae910b9eae06b52aca8af90c7')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '3a437534cd7a2ee152ee36455161a4b0c0b9de7d5deae6ad69faaeb138e9f919'), (14312, 'a703ae6e087ec9798d7f009a4c5c40c69bfbba4d84a07771f5498740df1cc695')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '3a437534cd7a2ee152ee36455161a4b0c0b9de7d5deae6ad69faaeb138e9f919'), (14312, 'a703ae6e087ec9798d7f009a4c5c40c69bfbba4d84a07771f5498740df1cc695')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((34108, 'fac643cbe407015d86567959350b89564a5c4ec3cf7832bb01ff0512fdb79b32'), (35574, 'fe983b234648385d8b04a47b35577caf792b8672ec41ce83d78e32593faf3493')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((72448, 'f82b337aa900907b5f3aa63e200bb8e1c98abd3bff5cb82f8460a23a8a5748ae'), (76113, '87c34c516b64d6d8949584083a75082efeb6f87583f74f1ecee424ffd0349d6b')),
}
PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG = 'fb891782119548a2fa2186f74b14e4daf36107ea965bc78ff7b4b440ca2712d8'
PRE_GROUP_READ_MOVE_AFTER_PREVIEW_MANIFESTS = {
    'function.accepted_polynomial_v1': '17af4fd5e2e759e2f1fc3ccdb7f80397f7850577eb5e50d834f4b3f6844d6e50',
    'function.finite_sum_v1': '88624d9952abf05403fbc9f90d6e9c2eab0bfc6e639ef9e387a5a819e7ea37a9',
    'function.fourier_partial_sum_v1': 'c0109caf0b99c3523d87d730d390a0540e6d6861ea3a5daea22aca378de843e0',
    'function.functional_series_v1': '7091dbf75cb6bb2f53b8332ea23881c37fa7dbf81ab9d3a96d8c4f396e034add',
    'function.koren_static_6bx7_v1': '32ee8bc92319cc94a493540bffeb47b3229fd239f13a8cb6772027eaf3e2b719',
    'function.laplace_rectangular_pulse_v1': 'd00971d154eb88a96ec26713d6e4f8220cf1b11fb9e1c43aae7632038d17786a',
    'function.physical_surface_v1': 'd8e3cdf7395e4c9a5b0f834297195e7f040d0950ff62af95c93e9d5d89f591b9',
    'function.piecewise_real_v1': 'cf3416bab8b4ac4ae12fd7961e8d27709cd4870c06a8d9d0182fd5238d285e85',
    'function.quantity_pointwise_sum_v1': '80ec2ee649b3993071ac30eeed0e3cf6ad4f8a4aee6abd6d2f73c2d15917bd33',
    'function.quantity_real_ast_v1': 'c7e080ad68d2e3b53cac4152ed72284a0bbf79c6dbbda8a19f8c855440e90dd1',
    'function.scalar_real_ast_v1': 'a87a9711529cc7470f341a12b0a8e3bcc11efdf193d329cfad42274b798bcaf3',
    'function.variational_quadratic_v1': '96eb30fcc1b655b85e9a167f44a3967e8721ba9dfae866c19e4ca92634f3e1db',
    'polynomial.scaled_binary64_v1': '7085219fae6f165575c30e6c3cad3f65e4760093091218a7993c91c97ba537bd',
    'thyratron.ge_2d21_formal_v1': '8a182206e71c29a7a5fd0c2e35e1e80889def4391cc9c92416bac48fb9647511',
}
PRE_GROUP_READ_MOVE_AFTER_PREVIEW_SELECTOR = (536044, 'cb810a084045ebac03724556c56312b308ad178c9c9fc3c2264a2cddcd59ecab')
GROUP_READ_MOVE_AFTER_PREVIEW_TRANSITIONS = {
    'core/tcl/dataset_authority_v1.tcl': ((31426, '04f63550cd21880e9735478e2a2bb8d1cb97f81200f872b3360f3d66b505973a'), (31847, 'ea956c11d9e5c1c8de3d89795e68b20f42573612cb7b16abacf5d3cc06a5b070')),
    'core/tcl/dataset_group_api_v1.script_bridge_policy.json': ((20659, '1edb954ffed1686e2d3ad0f82190bb995a79a096132e3cad201191a033ff5f0b'), (20659, 'e703a98502d3c3444711f60f82a7d52b47b9a6ec1452bbfb2b55fd2d0a1476f1')),
    'core/tcl/dataset_group_api_v1.tcl': ((25719, 'b0ed9501622035b4a22b738fef269c83dcd0bb04a3906318b6d8af8133633aa7'), (27609, 'ea7f98f4d8dfb72618c9305e4babc1e4313b47716990686144ea56ae73e0e01a')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((22825, '7aed383eb16d32827da88994311db1f17ab264bae910b9eae06b52aca8af90c7'), (22825, '2457fd83b84e7731c08bfcde773c0d635ce1ec70b81af1625602bc40e1767559')),
}
PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG = '02a6f504349320dbda2912b188aea269d3936bede9ee66d3c1167dbd2cf4d5a5'
PRE_SCIENTIFIC_READ_RESOURCE_LOADER_MANIFESTS = {
    'function.accepted_polynomial_v1': 'ad043bed418f3b507ac0f2ad399165f96b557be54946c68fdcf5135bccb23c2e',
    'function.finite_sum_v1': 'd44a32bea8122b2b08986a6d3c054f4dd2656ea99bb5c9483acb076b4998b7de',
    'function.fourier_partial_sum_v1': 'ae93ea8b1bd576b2f242b9bb731e55b0900088d9ffb661f017b9437164c22d97',
    'function.functional_series_v1': '29547f02250e328cdc43923b7526884a6c585eadb57f57c56978c5987d671cc1',
    'function.koren_static_6bx7_v1': 'a5774c346605c0e234d606ce63c0ee3d3b21843f7f2ff1cd3c9b139cde0e6ab6',
    'function.laplace_rectangular_pulse_v1': '99b8f0997c36c3cced4def1889ec18be6403d869b4bc764c6075a92e711a1ec8',
    'function.physical_surface_v1': 'b947af9763f2a3c09f2b6831a3c27b52757c705121097d92ef354e3d3d1803a9',
    'function.piecewise_real_v1': 'dce9dcee79970e27be87edc779093e138de65b8567edb7b4f9cff0afb5e71c8b',
    'function.quantity_pointwise_sum_v1': 'dc3ce66d2c1cab8645ca0146f9ed9e37f4475029ebbf301aa428865aaca97c89',
    'function.quantity_real_ast_v1': '4991e7a637fbed5a379813255c6d21a3d381e8934848615e9b4e1c95f8a3e3ec',
    'function.scalar_real_ast_v1': '0b280cd3c14e628947c2bb0ced502b7f78d413bde703e25beb2c43cd603c89fe',
    'function.variational_quadratic_v1': 'ea0457a8cdd531a92f9301deb2855acd18f27094d5d075aea9d86073291532bc',
    'polynomial.scaled_binary64_v1': 'c14ec6bf9eea029bca9416fe0a9b3f5baab3209889281d0c679f2eb6ce56049f',
    'thyratron.ge_2d21_formal_v1': '20a7557efba9259290621c96d50f2f941c7c9b473eec84bbae8ebafb9117aacb',
}
PRE_SCIENTIFIC_READ_RESOURCE_LOADER_SELECTOR = (540138, '99ec400f2cfd508743c78f1333e17ab8571a2d28b1316de066c67805839d419a')
SCIENTIFIC_READ_RESOURCE_LOADER_TRANSITIONS = {
    'core/tcl/resource_management_api_v1.script_bridge_policy.json': ((173957, 'ab0fdd4e05bf64dc1de7a81b797fb0a40ed0f739b0382197104158a7f39e06dc'), (204798, '7aa73785735ecdcf25458696659d6b7a3e55f292ea551440beff09050673364c')),
    'core/tcl/resource_management_api_v1.tcl': ((34594, 'df5bbd3a9379df2490c2ef9636b65af12210f4c3740c0af05c392f4732278275'), (34594, 'd94b3e3d29c2d0a17095e628f318a84fa56d836a65af038107dd7198f0671d73')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((254510, '42787154397451b34711f9ac8e51f494ff9966b185a4a0b0ac165e44467da47f'), (260727, '43f95da9ab8333c6652b1ac489b65f76ec251c1d4f7d2e7556b31dbba700a548')),
}
PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG = '348c06dc9ecc5d544a4ed7686e5b4ffbed86f97f9d59941dad93711a5dbf0acc'
PRE_ADVISORY_CLOSE_FOREGROUND_MANIFESTS = {
    'function.accepted_polynomial_v1': '3416f77df84e76f379641176031fcb3f65ac123aa607d5133116affd533e8b12',
    'function.finite_sum_v1': '1092721880102f8a228509158ea3f89842a8935afbea7f056ec1fc14ef7fcab6',
    'function.fourier_partial_sum_v1': '95a814d5f10a42073a4306fa6e8662e85b226c277954c208fd422928440bd471',
    'function.functional_series_v1': '7a25fa9d98da906979ed14cdce45b38afa958f638e9ced986b0666e1ee1bfb93',
    'function.koren_static_6bx7_v1': 'a674f4fc43b99b95f843e35acff7449f5ea99c60a77749736b4a813f027e7327',
    'function.laplace_rectangular_pulse_v1': '356e5fef96cbdd0784d302417a1b1a427283bcbc0076a5763dbf9af0280d2301',
    'function.physical_surface_v1': '230b7f225da5b94204618d7235407948727c1b1946cea787a03677a4c11d8e33',
    'function.piecewise_real_v1': '0784f589bb199ecad8991b37d893777dd77e588ded76bd2772979424ee0f67a0',
    'function.quantity_pointwise_sum_v1': '5113f37d65c7dbe47dc4ae174e30a98d6522fb22b1341bac830ed621ce8b8969',
    'function.quantity_real_ast_v1': '033a2dbf92edfa15ec6bfbb15687b95ef04dd0cf0c882c56716cd263f7e79e5c',
    'function.scalar_real_ast_v1': '390417b2ace57334d75921b2e40e21b7b168ed86f8be60f50b9b7a3753e35fac',
    'function.variational_quadratic_v1': '7aefbf3eff7b2a35cb90f448fe36a880c8edac7281dc0ffee33093a87e39003c',
    'polynomial.scaled_binary64_v1': 'd58243df8c6e52e572b470e71b43dcfb0ea8603e68cf5a3d58b0e4af8faf6882',
    'thyratron.ge_2d21_formal_v1': 'da933db2e7a88360aefffc4f9e631fd3ff5748fb521611ef2b19b77c0abd566c',
}
PRE_ADVISORY_CLOSE_FOREGROUND_SELECTOR = (544100, '67736671238c2f0a448cfdc9fe8ac38e1e518321c1c4321f4d06c8c49ec84a6e')
ADVISORY_CLOSE_FOREGROUND_TRANSITIONS = {
    'core/python/gxtxt_job_supervisor.py': ((148112, 'b4c48bafb60c11da576456398aaa9fc1448f4e7d8bb88563b70115deaf630cfa'), (152956, '876ff8ba46d874b6b2f171bf2ef7f6d7334d1902cb5a1469b590da10c94ce299')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((152165, '3ea488c00d32c98c85a8391da641142dc46ee68d4b23c55919f64b4cf5fac3cc'), (167024, '2f971278d64fc3a43dbd361d874f6bc046e8ca37a48ce359445bd087d41529e1')),
    'core/tcl/dataset_metadata_ui_v1.tcl': ((21344, '7170d427a427c19b1542c474d043ff46c602248aa6d0666669134f7108ee4db3'), (29918, '0dfa228efdc95aab274da26344b0b033cfcf05e40684689ed21ab46596eac846')),
    'core/tcl/dataset_metadata_ui_worker.tcl': ((5596, '4c226f228b38a092a44f318b376e22fd4121160ae2c9937a31e64d49dcae67fa'), (6422, 'a10587cc8dce31b63610b55a337a893a5fbd0d76af2f7f8094ab8334d043a3ba')),
    'core/tcl/dataset_preview_cache.tcl': ((58327, '212f0127238189e4d52b3ce3e15917cac6ff023c80a16d23e21b3279612c6115'), (69504, '52eabb3500b51b5c24b14663e294d2d01ad4997200309a3d9734714180a78529')),
    'core/tcl/dataset_preview_gui_v1.script_bridge_policy.json': ((16300, 'd2cb964a0f63fd007d6ce43a3413f23d57ff0a67957d6f749744c67316f43e73'), (21459, '272179eeb35213e130a23df330542d88ba769a8107b59919ab7545b13ec2b97b')),
    'core/tcl/dataset_preview_gui_v1.tcl': ((48779, '008c2bd263121f4f3ffeefcf462f263580126749bcd6e5816726358392ab944b'), (48785, '1f766f674688dfc2413c80001da95434fddb6da6affb9257433ff4917ce71055')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((33379, '25c946f2b52d91d7ca48312062af1e6fd95c16a6424ff77b3e505ca064437849'), (44812, '767b9cf282d7dafbd051e31bf68d2298efe20a03c528b9e167e8aff6b33c3ee7')),
    'core/tcl/dataset_scientific_read_cleanup_v1.tcl': ((12566, 'acb65c4c19b9f8ed6295203297f5f68d0f0e78733b6faa43b73fc7a1359ca5ca'), (12662, '3eb3b7f5785f2f6234f1bcde4f9afb902ff7201eb869ca8e6af5fbec72ab2558')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((38669, '6c16bc88d87a993e804b610acb5b4d7167de3eae9c2cb851d2c8ea361ff15595'), (38717, '361b75f1f65a22a1f5364e623b96d199f055130580e58bec6b3b1daf63ede6a8')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((260727, '43f95da9ab8333c6652b1ac489b65f76ec251c1d4f7d2e7556b31dbba700a548'), (261715, '2a7cbc48eee65ee2a3eef834b0adc881a21f49d09c593e9f93859f7c5b5e17e2')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((515496, '0f4ebc08d2f3f6c6953be17cc511316a8cdafa50b9842e9c81ccb7ae59e1b298'), (534868, '2c9bc1fdfd55bb84cd1ffcb5b834fcfd0acd0beb0a41cf5a659c3c512e4416d6')),
    'core/tcl/script_job_request.script_bridge_policy.json': ((778, 'f03d2286f956ec21d691ae0cb39d720141174396eb8a3693a3e60107289cf9f1'), (778, 'd23f91824991bd7c51f28fac719435027d797cc5fd42feb5d7e025170ffd9bf7')),
    'core/tcl/script_job_request.tcl': ((19946, 'a46b9b4afa9472c5365533cb1f17521151632ba8d3d757a61dd3370fb3db253f'), (20159, '9b260daa5e0a7d09789e3b2e0cfdfb66583c1e129e6667c61bf352d22d501643')),
    'core/tcl/session_workspace_gui_host.tcl': ((36208, 'e8bcf835cf9561b187ae2840e2be7fb38004dc8ad88b80f4950319ac23fa556b'), (38283, '7dd328df38bdec9182a6bacf1d42d2fe43bc71df7c62d3c06a38cf3be665d219')),
}
PRE_ORDERED_PLACEMENT_DAAA_CATALOG = '57801c73a44662239cd9774b43184353095f5ee2b9412498a3a68eebf4e4d995'
PRE_ORDERED_PLACEMENT_DAAA_MANIFESTS = {
    'function.accepted_polynomial_v1': 'f822021408bb3fffa3e98c9664e3d9dce70dab0caa25af37158a7217332c589b',
    'function.finite_sum_v1': '0e32dc3112f56fea35ce13f8bd8a9576ce69c2d4bcc773b207a5873b99ef008f',
    'function.fourier_partial_sum_v1': '4ca2ad7d7ea4f3dba7c538bc4edb0c9f4fa3f979faec1a2812e42115a91a9a5e',
    'function.functional_series_v1': '724a9f97417121a250e3d7d1908dbde236982fd559841cf383e7c2ecb01fad29',
    'function.koren_static_6bx7_v1': 'fa4f2f923ec45ca23b23a7492953f9a922ee8fa60d3f0200de7f747e730653ae',
    'function.laplace_rectangular_pulse_v1': 'f78cc0ef79b61f5e357a73688544fcf697b038643fe37204e804ca8b5775e375',
    'function.physical_surface_v1': '430eda8e178edcf128cecd80d4869288dff164bcc2ec02a3eace9720ab14d654',
    'function.piecewise_real_v1': '3dc29d691c4ddfb8e60fee89d9873adc48ec7118eefc7fdc806356dec5c895ce',
    'function.quantity_pointwise_sum_v1': 'f8f6fdd70453a0caa0e06a6c202518a343439775364173b8f44e5b22c2c9e1a5',
    'function.quantity_real_ast_v1': '9c9e3b33096945fffe70bfad2b6ab919358e11897c1fbed5336c1b94484a98c9',
    'function.scalar_real_ast_v1': 'a55235e41cf152c7d202eebceefccd5f3f1c16ff1525181caf3e8fde38220e75',
    'function.variational_quadratic_v1': '2f4b10cc52ee4ed3715bb8ce0a1fd7e9c5ddc9efe60e94224d5947be67cad490',
    'polynomial.scaled_binary64_v1': '4246e80cee79a9f7c659797c6fa084ce61a4504412953eb50ac3597c649540b1',
    'thyratron.ge_2d21_formal_v1': '049638a908db1356c104074e2ed9aa368ff6490e160b7c9aaf45676620ba701c',
}
PRE_ORDERED_PLACEMENT_DAAA_SELECTOR = (550415, 'dc8e9707bb413bc6a53b1b99fe30870d319327fa5755c167c7f886a221d7d719')
ORDERED_PLACEMENT_DAAA_TRANSITIONS = {
    'core/tcl/canonical_dataset_api_v2.tcl': ((72018, '6dbc2ed5797b0c0183577a08ff021c3ba648c734cecac047af33d82715ecb44a'), (72042, 'c9d827aa59613daa148434355e043697fbc02258ad44183f8d4a456c88320f3d')),
    'core/tcl/dataset_authority_v1.tcl': ((31847, 'ea956c11d9e5c1c8de3d89795e68b20f42573612cb7b16abacf5d3cc06a5b070'), (32360, '5d8097187e6bc8baf046117e82b32b6794b31377e3a5a9b034a36fa76f583bc4')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': ((24830, '2bb6e193715b2fd6611a4398176816e54e778fba55cce5c8c7b48db0807aed0e'), (26870, '6d6ee7a109d06994b427478300df81b660f075a777a7a47072acc3e8b2281525')),
    'core/tcl/dataset_catalog_events_v1.tcl': ((42163, 'd16fee28adf7282f1040f9652361ecf94960105aa0a1422e357ed067a0abeced'), (46071, '8dd7c9832f49c29d7653fdb6bb87598d80c58cc09a2b3e5de00bcd84fcc02ae0')),
    'core/tcl/dataset_private_metadata_api_v1.tcl': ((6508, 'c5d5e649ff5c9f60bcde86bf17883874a75cd8c8f94041372f14473dacc9dd18'), (6724, '51a8bdbc23c9a053de3bdefe335a6d97a100a6b73df6ce51326e9ed96b248210')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((22825, '2457fd83b84e7731c08bfcde773c0d635ce1ec70b81af1625602bc40e1767559'), (22825, 'e65d54a06b4239ced89c7687bc4c90d8a7d0a1fc5344264dbf882314bd785d77')),
}
PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG = 'dc082ba28a6850e34b185e72707f431d62fd42830e70912eb7959a873e473340'
PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_MANIFESTS = {
    'function.accepted_polynomial_v1': '8b68da9b8e65e68167e8dc109b61ca908cf97c60020ba231f8b775c3d135f76e',
    'function.finite_sum_v1': '2201f14bad7dc971f038e630bec9c1d62db54e4e624167cc55a14dacae1d7cf3',
    'function.fourier_partial_sum_v1': '08d70b4fb44c80fe02269684bbe51c9585dcd4ab289e97a256daacfba1091eb0',
    'function.functional_series_v1': '6466fd545178e749281e71176c9acfe9fb352c263fc55af2c677f04fe409f804',
    'function.koren_static_6bx7_v1': 'a1606d90b14c3ac8a6680bcb1e57f439a025a705d7500f248d4d40982e8420b9',
    'function.laplace_rectangular_pulse_v1': 'aa6a8d38b202126fb66fcf8e5aab72742810a25a2b917c531c94f2b1d5432f3a',
    'function.physical_surface_v1': '7ffad4bc961b534f1bf635d0823a9c2c00d85165fef5a624706759122b9eae19',
    'function.piecewise_real_v1': '4fc635b271cad7cbfe29ad6fda6595aac90d8ddc735ec7b00b2447b960b77fa6',
    'function.quantity_pointwise_sum_v1': '451d02e64a5198c2dac1407116c595f047742d06813f167311aad9d278659910',
    'function.quantity_real_ast_v1': 'e60dd4cdabc101160f1c471ceccc399577f8e9f2cf0f3a26b1e491f25e94fe17',
    'function.scalar_real_ast_v1': '56027507a9403934f24bbc3cd3f7d8a44813edebd20a048a0fc3873d0ae3b231',
    'function.variational_quadratic_v1': '95647ba98ed1e1596f441c2180a9c2487394818a02595fdb298ca9f9c0dcd8ae',
    'polynomial.scaled_binary64_v1': '5bbbbc9308ac2b55338597273b0622243bd72bf5af4dc01dbca83c3986c84031',
    'thyratron.ge_2d21_formal_v1': 'a24555e43b660ece3ae32e1dc2f58781d072f7e9a422e29ac374d280a5c931c6',
}
PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_SELECTOR = (554764, 'ac0df66f4539c02f657870fa9aa80e901c71a2affb550ea4dab70cc8322ac599')
SESSION_INSPECTION_PAYLOAD_SINGLE_READ_TRANSITIONS = {
    'core/tcl/session_inspection_api_v1.tcl': ((34448, '2ad923ce48a2e4b72cbe0fbcbbf05bdb3e907a1dceb985a51e48d22d36fd6bf9'), (34638, '62d20e66a0549d7e880997f70b4187981037ca5be926cc860dd80825177f9547')),
}
PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG = '09aaa8c4dcaf0fc345ec5e1f5f72de01b71f60346c33bac83836da57f99256e9'
PRE_CANCELLED_PREVIEW_BRIDGE_MANIFESTS = {
    'function.accepted_polynomial_v1': '7cedf26248247d58cefcd134c45388745d06a1a4b7d8320f5b3b1916e8dfd9e4',
    'function.finite_sum_v1': 'dbdd9ffeef239b9bdb0f5aa506586d2e30d6c3f8865c6f49a2ec8c4457a59fe5',
    'function.fourier_partial_sum_v1': '607cb1447ac3e06e5fa671f516d12e7b3f56a427d4cb4c372ffc8cec519eb281',
    'function.functional_series_v1': 'a70f5760b41188c29f2773c2c7084b2a8baa70e7c507fb41d66f12b0d37dc6e8',
    'function.koren_static_6bx7_v1': '80be94a2c4f02e6bf3243d56f4fd937518b513f941ba9a516a531e30a24deda9',
    'function.laplace_rectangular_pulse_v1': 'f44bc7803688c0baaa1e90d0ef1b80fea60b93d074ff7e7d187fd27c83147253',
    'function.physical_surface_v1': '6d88e8b7b5aafba41fccb267f81c5ad2275ebce96839be8e1ebf58c5c4b42766',
    'function.piecewise_real_v1': '93234fbd8815ff02b00856221c09b0035a421a2f109044283e1154042e5084a9',
    'function.quantity_pointwise_sum_v1': '4a819367e5efb00aec5f6da8eb652787a1a62209567ef9dbba1a37496e3e47fe',
    'function.quantity_real_ast_v1': '8e06552c05640b7a2fa883d7858b659146e73a27e988d35c958e32a3e15511a0',
    'function.scalar_real_ast_v1': '995a271e4df5c6cf36cb6d19ce947cd9991be920ca8de3e23318e30f60b2b308',
    'function.variational_quadratic_v1': '78e227644a89f19008eeccb6eebf975440fe7e728b8dae62fac5de43ba33b954',
    'polynomial.scaled_binary64_v1': '178118a2a9a2b1a64fde036fb34d1e764b3cc7b89f719ffeab6fc7a5239b26ce',
    'thyratron.ge_2d21_formal_v1': 'f5e6e43fdd47bd9788115179ececab3cd748b56b5e778dffc6630dc74d5c98fc',
}
PRE_CANCELLED_PREVIEW_BRIDGE_SELECTOR = (558431, '1275614f1f7359550accc4ceb41421d9ca5630ac8bfb387258b0af48ce3887a1')
CANCELLED_PREVIEW_BRIDGE_TRANSITIONS = {
    'core/python/gxtxt_job_supervisor.py': ((152956, '876ff8ba46d874b6b2f171bf2ef7f6d7334d1902cb5a1469b590da10c94ce299'), (155757, 'b1da7ffab33941266809a82dc18feb3b2b7711a54394d2a77a7dc5d509c843d6')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((167024, '2f971278d64fc3a43dbd361d874f6bc046e8ca37a48ce359445bd087d41529e1'), (182239, '18727762168aa7e1c545eba2d4ece9d4b8c29d667a5f6c15fd5eb0e23dd9620f')),
    'core/python/gxtxt_resource_manager.py': ((62016, 'f7d65b970dc2688caf35bd950079bf41dc16e653020c5a2e58a5daa321ce799a'), (64495, '8bff37f11bc7d20517a9b70604903681c5705efbf5e8db86aeb6ffe94ff80085')),
    'core/python/gxtxt_resource_manager.script_bridge_policy.json': ((25346, '00e209fa55aa869c0bdf8d482a47ece2a37e1dc146689442194b95068d0862f3'), (31873, 'c6b10d8888b6528fc88274910b7bc5be7f65ca00c49236bcc1316431154a6e1a')),
    'core/tcl/resource_management_api_v1.script_bridge_policy.json': ((204798, '7aa73785735ecdcf25458696659d6b7a3e55f292ea551440beff09050673364c'), (236531, 'c6ab248de426e5e62492a84a7192603d7a22d792c1cbcc62a67ae48179af8271')),
    'core/tcl/resource_management_api_v1.tcl': ((34594, 'd94b3e3d29c2d0a17095e628f318a84fa56d836a65af038107dd7198f0671d73'), (34594, 'fe7133657671c0e54e438c2680be21d79d59ec18dc41a1f1cc523b32abb82e62')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((261715, '2a7cbc48eee65ee2a3eef834b0adc881a21f49d09c593e9f93859f7c5b5e17e2'), (268108, '5ebeafa273cd923a19a77591770123e4cb139d80a5972c73690c850c664e43cd')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((534868, '2c9bc1fdfd55bb84cd1ffcb5b834fcfd0acd0beb0a41cf5a659c3c512e4416d6'), (554690, 'f70664c5b5083d53aa5f6adaec3cdf6fd6ee406411ca356dd12a678b5400f1de')),
}
PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG = '38fb3699da7ddb66dd2d12eb634caa27ec5026fc35fe86ceb067bc9bd8ae0db7'
PRE_STORED_FOURIER_GRAPH_CURRENT_MANIFESTS = {
    'function.accepted_polynomial_v1': 'ee1cff6777c7a6d18cfad211f8c1f255e4d59017d5a222b7f67ef0cb63ce215d',
    'function.finite_sum_v1': '7c268547491e9c3a82d1b9dd87a2ed118c017ab66c5a0889a547bdb4e24fdca4',
    'function.fourier_partial_sum_v1': 'e08cdcc483d7f8e18e572c6da13f5a67af2f0acf886f171d89fac07b8f4a9655',
    'function.functional_series_v1': 'e771070f22dbd3e8f41c51f796cefc1fefe2bf4e406904f2179e0a3d7ebcda19',
    'function.koren_static_6bx7_v1': '0d1c5608215c858729ca3548628ba84813a82f1bdaba4590186c2604f5818063',
    'function.laplace_rectangular_pulse_v1': '867c1ec40ed8be1f5dd8ed6e866f048197d8c5ea569a8a48e8c9ab5bb91e1797',
    'function.physical_surface_v1': '2a1eedd0c3c2b0ca77aa0c33894c1d562cb41ec769604566c4dff70cf640d388',
    'function.piecewise_real_v1': '2b3a17a6ea7909a66e7bf1b62309fbcca47dd9572ecdc04a2d4b0f4e332f7a07',
    'function.quantity_pointwise_sum_v1': 'b2b6da5b39a10ad9902452b6696b588a092645929883e62e6e85d8c7820821be',
    'function.quantity_real_ast_v1': '3de8ddd4c199295458fb39342ad5204b9a1fd540e226810eb1fa86204bfa28dd',
    'function.scalar_real_ast_v1': 'c4bb78b367b77081e83927f2268223d7458c2e0502399c8fc3f2976e3233285d',
    'function.variational_quadratic_v1': '5a8bbec3c25b6f1c11c679816cd42c21418042caaf36b2f52232e020935aca5f',
    'polynomial.scaled_binary64_v1': 'ec3114239cf5744055f01039d80b2f3428a1521c2f153271f15a496b3b17fc37',
    'thyratron.ge_2d21_formal_v1': 'd61919a410b482c70f495da7c6b90ab311cd1ffc8326268ce0feba0f1e2ac27d',
}
PRE_STORED_FOURIER_GRAPH_CURRENT_SELECTOR = (563300, '000c6bf9fd7151f840003a5f44d5b7472866637ebd99dcb86ce29258a0c7ec77')
STORED_FOURIER_GRAPH_CURRENT_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9877, 'b0ee80c896f0fd9a921d355c806fd51c2cb789ce5c7ac01f21fe51d38ea1f2ed'), (9877, '27f7ba6ff7d63e3b63b033fc5543a038e96dc2f953b8c7c87423e4a08b9f1c1a')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9877, 'b0ee80c896f0fd9a921d355c806fd51c2cb789ce5c7ac01f21fe51d38ea1f2ed'), (9877, '27f7ba6ff7d63e3b63b033fc5543a038e96dc2f953b8c7c87423e4a08b9f1c1a')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((57951, 'a39da366a5a6d35679e604cfa90264eebe62c4a5ad8de58513025c395068f0af'), (57951, '7471c3133ae6168dd212ef5be48701cb284c40b5253c94a4388feedfcccfb0e6')),
}
PRE_MATH_CALCULATION_CLOSE_CATALOG = 'fa723d0b3457d6d4584fa247e318075b78d288b65016145e486bb09eaef6752b'
PRE_MATH_CALCULATION_CLOSE_MANIFESTS = {
    'function.accepted_polynomial_v1': '103b5096231203043be3d48d4c2bd110ba997e93401dfe4bc4b2fec19c307db5',
    'function.finite_sum_v1': '0bf946dbde483b488270e6db0dbfa7a041dbd71f0559efcabb65803641285925',
    'function.fourier_partial_sum_v1': 'da838fe2c3aa1be6fb450969a6f5119e580ff8ac7c218d599e98a3acba3c747c',
    'function.functional_series_v1': 'c380da47a707a50e33232f32c69aa3a4c5f10e3b3c66be06dc743e7b3c939f06',
    'function.koren_static_6bx7_v1': '2fa61bc33bb80dfb4205e603c36d228f029216fb994701f3fbafdbcdcf6da9b8',
    'function.laplace_rectangular_pulse_v1': 'c6ffedd6cfbd1550e07cfdbeeb78abd0bed3df034ece3dc7d8f96663ddfc03a7',
    'function.physical_surface_v1': '74c1c800b0dfeb0b8146d2abe66daa6d99cf23481e80f83b3483d33f0bc79bec',
    'function.piecewise_real_v1': 'a77031e3d62d79df8ffa47c7b70767e3c20464b6dd353b155c714630c998f19f',
    'function.quantity_pointwise_sum_v1': '2886b1618f7ff400e54a7648e97acc039df24ef684e0edf4a2cfd080eb1b6fe8',
    'function.quantity_real_ast_v1': '920fd23b25637cfabb277dd50f0cb24f02a4903a4fb75d3c38875ad6a0acdefb',
    'function.scalar_real_ast_v1': '41ffd8766d0386c61387549525bc951bb1e4e65bd013af91048b0d99e9ea4afe',
    'function.variational_quadratic_v1': '25a762cd739ef8591f5a8f2bb3107fd789d118a494789b54ba4d9ba9cbd451c4',
    'polynomial.scaled_binary64_v1': 'd4a0aaf4bc3b4228738007580f18d68d3b7bf2b47f3f9ec1e40c12781c5978cc',
    'thyratron.ge_2d21_formal_v1': 'a641dec823f0c6dbcd4c974aa416bd682091abfef92eff495ec68122f430b3dc',
}
PRE_MATH_CALCULATION_CLOSE_SELECTOR = (567207, '09b1b6e58ae471d393bc5c456111f6e2674b758eb67e3aa1f2afd84f557d8629')
MATH_CALCULATION_CLOSE_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9877, '27f7ba6ff7d63e3b63b033fc5543a038e96dc2f953b8c7c87423e4a08b9f1c1a'), (9877, '55ff6edfe2476a5d9d199e6776addcc938b2f2941c3db3c01aa04c7f3bd4fdf7')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9877, '27f7ba6ff7d63e3b63b033fc5543a038e96dc2f953b8c7c87423e4a08b9f1c1a'), (9877, '55ff6edfe2476a5d9d199e6776addcc938b2f2941c3db3c01aa04c7f3bd4fdf7')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_model_tk.tcl': ((63510, '56f76f55621f6b52740e2abce2c44b23dd06bdf5dcc33806874baa9d78c23bbe'), (67003, 'd37c1c9f05037266fe92d2cf87a0d6138d06943faf7c78ea9216a32deb8a7f67')),
}
PRE_MATH_WORKSPACE_DIRTY_CATALOG = '36b01c5178ea44859626400c26bff020700872e12ee1a3ec76ed75eb4c4936c6'
PRE_MATH_WORKSPACE_DIRTY_MANIFESTS = {
    'function.accepted_polynomial_v1': '3e77016d21e2c5827924c8174611d97f71898e86037111162ce37c7fa4c967b9',
    'function.finite_sum_v1': '727ea43f0ec1ae9bae7c88bab0c49b493911df346f46f08d14945d1b546b1027',
    'function.fourier_partial_sum_v1': '9d02825c3f15a34dd5518188892e461f1e36aaa66aab2c245f52b968a491ebed',
    'function.functional_series_v1': 'b5bf9d3d3698320f17a5ab3deef393f3c158eab0168a71d9c266d9d8202403ca',
    'function.koren_static_6bx7_v1': 'da297a04ed6e4026180bc3a94c045c5ec4a9f4b5cff0a17a6f38cd1c5892df7e',
    'function.laplace_rectangular_pulse_v1': 'f1f8e0ad36751eac44401b33e89067d3fd71ae1c57283f225c0efa2d0f4a502c',
    'function.physical_surface_v1': 'ddcd2b7fcc9a95892cd219afc284bacf820fec74112a882c65ab7aa475f5c89d',
    'function.piecewise_real_v1': '39599ae75a31e45ea130ccd002bef06a590e2cd44bf93529ff7c40be71d3adde',
    'function.quantity_pointwise_sum_v1': '00345a481f16b5c631a6795161a386b7356f01f3ef6f83fb5484f38153cb6ba4',
    'function.quantity_real_ast_v1': '1e4b1473e8fae2a216611ce37fd28cbdc55d06414d1bf35d2eaa89687c6f5d87',
    'function.scalar_real_ast_v1': '1fbbf922d673b34f18d3bf97ec9d13d3236903ba8bc39867818a9aa724254869',
    'function.variational_quadratic_v1': '018ad1d077a8c5a226632b20faee1034f1fb87115d03d6c9f40875336bafb9a2',
    'polynomial.scaled_binary64_v1': 'f961040f1aa4b894a45f52dd59fcae155bc57cc0fae9d0fd5950d7acaed68703',
    'thyratron.ge_2d21_formal_v1': '00250530b40765c1da244cde60dc0f176bbaa7926a2273838b6bd4690d65247c',
}
PRE_MATH_WORKSPACE_DIRTY_SELECTOR = (570975, '613ad9e42d92f78ba0c6c6c90aa2aaba69b0fdea6545336e762bee5497b2cf92')
MATH_WORKSPACE_DIRTY_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9877, '55ff6edfe2476a5d9d199e6776addcc938b2f2941c3db3c01aa04c7f3bd4fdf7'), (9877, 'cd0328cbae6ac8ca7116ca531864f3fe7272f3045bc4fa2b9d79aea7584e3113')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9877, '55ff6edfe2476a5d9d199e6776addcc938b2f2941c3db3c01aa04c7f3bd4fdf7'), (9877, 'cd0328cbae6ac8ca7116ca531864f3fe7272f3045bc4fa2b9d79aea7584e3113')),
}
PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG = '86748a571871b30c2a1a67266e83c580745632dc332367ec97b26a75824b0f12'
PRE_ADOPTED_PREVIEW_RECEIPT_MANIFESTS = {
    'function.accepted_polynomial_v1': '92dc4a93a0008c9d15d077db2f2238e7b1896b7c39a42d7828bc0af904ebd380',
    'function.finite_sum_v1': '1f41ab73be7b5de8df32da4f8f204416fcf7036a32b42677e82a487866d3d1fd',
    'function.fourier_partial_sum_v1': '996ea9eb2d583fef164170669a2d7a06ec25d622f60e73c85368167395cf9731',
    'function.functional_series_v1': '6aaa1ae214f4b37c0c3dc2bb21261559662d3f85c5afa1d62171412ab1081290',
    'function.koren_static_6bx7_v1': '553decaa2f874ede8c0cef2091c6442eb909665c2eb34edf11e9da904ae44b18',
    'function.laplace_rectangular_pulse_v1': 'b5acd76ce5744be0a54cfc36e4a05355b7f1d273ff1d0006481ca3632e81ab64',
    'function.physical_surface_v1': 'c908941d8e04563701ca7d5d2e67b4609a579e14d219e045538f6db35de3bb83',
    'function.piecewise_real_v1': 'b23254a7c8fa2a7ed422f44dae02d86b1c6ab2af47f4bf6f6f17b52b5786775c',
    'function.quantity_pointwise_sum_v1': '40fc1a98077c1e3d1381b88985b2b138def82e7584c932056ebbc8afa442d65b',
    'function.quantity_real_ast_v1': '83a728c8fa133cbf53cb25518a721575e0ed8f6518ebeea7f161fb72b0ae77d2',
    'function.scalar_real_ast_v1': 'dab2d897ed72efb57a1902f2b20dc2d37800ec2e9c9dc8f1705af8b3d8fdc6e6',
    'function.variational_quadratic_v1': '0acad67f5e623694187fa03ffe886e72234fd54bb1aa14ef68f5e8667fe923c1',
    'polynomial.scaled_binary64_v1': '049fe5c8b0d01dc5a033b553d3820c5fd44dcb085c749771e7ec37e73f1d62da',
    'thyratron.ge_2d21_formal_v1': 'bea17434f23c6559bcaf824e7e19b9d99c92ef767e0478a6a4e8fffdcd7772cb',
}
PRE_ADOPTED_PREVIEW_RECEIPT_SELECTOR = (574462, '0bb00c2634be5c4c153fa0dd14e99f14365a9286a61da09813f9d630b60ca935')
ADOPTED_PREVIEW_RECEIPT_TRANSITIONS = {
    'app/gui/dataset_preview_live.tcl': ((91572, '9d581a4c03c9edabd3aaa534b7a3be5f2345144916d7801fd9ba89e8a1c6fe1e'), (92412, '566bc4fc19b2d727884a830ee2d929302f85d356572957c599d17a2bf819d394')),
}
PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG = '3cb57c3557051f4418d3acf2866f48b1890cd5ae338c5fb15895a5b408158849'
PRE_VIEWER_CATALOG_ICON_D0DF_MANIFESTS = {
    'function.accepted_polynomial_v1': '8a8a10c9485754a7fe15077e28bc925230008da6dcf3d290295cf1f4351c0b51',
    'function.finite_sum_v1': '4705ba0e9c16169d36fb8a11cf40302f66ff9a6396ca6770e95ffc0d2be4b319',
    'function.fourier_partial_sum_v1': 'f31fdb69bd69a6558918e22323faef9167a2606e5290b8835f151aafb307a717',
    'function.functional_series_v1': 'e63cfb533b32754af25d5c4e58fe49547a4320edf08c9a4e877608dfff58a2f0',
    'function.koren_static_6bx7_v1': '66ae620d1912715cb5913e1cb415074c13c204ab0fac1c1c2e430be6a2e52b51',
    'function.laplace_rectangular_pulse_v1': 'dbdadfd2352f1cfea76703bc8c1a05a047d00f6e99892dca1eefdb6dfec027f6',
    'function.physical_surface_v1': '9076007f3069807e890b6d6b72650434254568992dfdab0e33b659d17436de22',
    'function.piecewise_real_v1': '772da8b6e393c3e804683f842212da052d26c515da27c8ac7dc9f8050bf80229',
    'function.quantity_pointwise_sum_v1': '1c6e89fe96bbb61d42484825aed331ba7fdd709254ebe8f43d1b6fcf45f21099',
    'function.quantity_real_ast_v1': '5d65607d61f51cd777cfac9abe3fbd6604b5abc30deb8f3d1da6e770647c0ec6',
    'function.scalar_real_ast_v1': '97604df8cfca7a12c13815cf3e730f526bae48216812322e419855f3ababd099',
    'function.variational_quadratic_v1': 'd64e4a0258397f5bc0cfa137cf741797778b0824788ddfe67d8a7f79483a65e3',
    'polynomial.scaled_binary64_v1': '518fca3e54f1352c151530df6c2c0d4f015df847751be19f35e68270fea8b56a',
    'thyratron.ge_2d21_formal_v1': 'c7d59afd6aa9acf4879fa1d026da4b9c826697710659a2686d38d11a3fd18578',
}
PRE_VIEWER_CATALOG_ICON_D0DF_SELECTOR = (577778, 'c201b9961dc855fb1f6555b716d700a89475725599e97bb72f24da99ca85cce4')
VIEWER_CATALOG_ICON_D0DF_TRANSITIONS = {
    'app/gui/viewer_catalog.tcl': ((13909, 'd994fb146fc6c22288cd9b3f6ca63201bea642b4c7dbe84b17c3e235644b9611'), (14353, 'e168d9db63b61d1067a46daeff46ef9b74fe0e5223d627dc9e24e404c0e6fc2c')),
    'core/python/gxtxt_viewer_icons.py': ((16873, 'b3b41b5e0ceb4f25b2160605c3489d146fb725b261ce930af3ebe5c330e098a4'), (17180, '27615aa2f879cbd1256392bc85d5fbf0dce206ea4d7773608a63f8e247ae7e7f')),
    'core/tcl/viewer_gui_icons_v1.script_bridge_policy.json': ((14627, '71f23455442273a702e91b0cb491324983218c34328cd4ab90034dd6e04c3777'), (14627, '70937b40ba196dcde952472fe0db4d0ef4d680abe287ca1cf46699875d85457e')),
    'core/tcl/viewer_gui_icons_v1.tcl': ((16036, 'c8c0f2fc2d023472ef975bb98576e54826ed56743cc9e7e246bcfdc5cc154c8f'), (16275, '4fa13fafe3a74049de03174ea6d2921514c859ce6765e36bc664ef0ef2778089')),
}
PRE_CATALOG_SAME_BUFFER_7B_CATALOG = '5c925bd1d49c01f3b7d48186f263f906309638dcdd6da28127af2a6a70eb2152'
PRE_CATALOG_SAME_BUFFER_7B_MANIFESTS = {
    'function.accepted_polynomial_v1': 'b7416cda0887b5e280929a8b53551ee7ff9ed33f4a67a0c9a6cbaf8ea9ebd3a1',
    'function.finite_sum_v1': '4628c72c32ab3c43d25bbacdb7d085d6e83143e23ef3a9ed8f0ae39b5831f635',
    'function.fourier_partial_sum_v1': '54cfde8bab8c59a535ef4927028ff202f6ef9428b6b5e0dc43b23c9f8e2acdf7',
    'function.functional_series_v1': '802dce1cf3c948b0f3f3defb15e03319cb9ee60b5e99208c3ae58c545edd5a94',
    'function.koren_static_6bx7_v1': '1b9a933342fe209e65d38f8f6d2fba97f95d32db6281ae3a53575a563dfe3b45',
    'function.laplace_rectangular_pulse_v1': '90d4804e1aaa1c7d1b5d632a3ee4bba88c56be02431dbb083fef33c7937cec39',
    'function.physical_surface_v1': 'e4135d8262ff5cc321e11ba6512b0839fded1a85d9ede1f0b493ebc2b0b56c00',
    'function.piecewise_real_v1': '8e65186692acfeccc9d2659b864376f3eb0ec88bf1a04464d806143c93987395',
    'function.quantity_pointwise_sum_v1': '60ffeb4d33edec0528aad004a374d0a25ff052924533f888f4800d35ba6d0bef',
    'function.quantity_real_ast_v1': '0041b8020589bb76c9df04557b4b83e52c9ecaac530cb675421c89d148dc6f11',
    'function.scalar_real_ast_v1': '7e369dce0f710c8b785eb35f77215448cd43642166da97d56ea2938288a816e7',
    'function.variational_quadratic_v1': 'aaa5f7ef9a2f27aeebe3a13567fcb4932be89220bb1dbaa7ee2d0b47e9f3f126',
    'polynomial.scaled_binary64_v1': 'a8f48bdc1ca6c353a4a656a505d6a5cf4b3026c9dad5c21deddff792e4f90002',
    'thyratron.ge_2d21_formal_v1': '6ed254cdcaa75885677f6c14435eab21293c2c3e34454a2f8c5f3d7ff2162b19',
}
PRE_CATALOG_SAME_BUFFER_7B_SELECTOR = (581722, '399294fe7427390800d1ac189e8e695cec3e8210a9c4d68e5003435812a9fb96')
CATALOG_SAME_BUFFER_7B_TRANSITIONS = {
    'core/tcl/dataset_catalog_worker_v1.tcl': ((29827, '9ec6e43412c0c01bcf90e2a74c9d7c4d864881ff0499bb47f829dc7c76f87d00'), (29715, '2dae7af027c64b600bc80d656fd2291f507c87447e7da23eed315894d016a2cf')),
    'core/tcl/dataset_metadata_api_v1.tcl': ((29050, 'b015bf5bcb6b4ea3a8f8d692a75eb09aa931eb1ec1f44946cfb72efc89fbf1bb'), (29473, 'bf7d379187dd04204ce473ca94adac559a8c488d7f1dc9a0dcb941ec4a347999')),
}
PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG = '504d917bbab109e00575f3269e07ad63dc680d500962262a6834d7126fc9603f'
PRE_SPECTROSCOPY_OWNER_137_141_144_07C_MANIFESTS = {
    'function.accepted_polynomial_v1': '94094044ccec1a88a79274a81006a54b9df0ed03c7c0fe4f3a33e8a163e51a8e',
    'function.finite_sum_v1': '370208c23b31771140c4f9f859e9bc1ad36d52ab6e1003e41935670063a09779',
    'function.fourier_partial_sum_v1': 'b5a823efbb53a2059e75e9018c9094e5299ca0c102e8e8086291c852456ca929',
    'function.functional_series_v1': 'cef296dd99a17326167222b844c29119dcff4814a6bd81cfca7ab4f93a2c81b7',
    'function.koren_static_6bx7_v1': '551693d752de646686c620686a17edee15c4b09aa271501fa2ce19eeefe92f6b',
    'function.laplace_rectangular_pulse_v1': '87bc7af16169cac52c6bd9a341adebaa5aa8dcb143a576de2b22fbc4fbe512db',
    'function.physical_surface_v1': '0e60484a4b553da7761e8406c724c4d213c67b9849914d4535be8e436006d381',
    'function.piecewise_real_v1': '5c315aea321b8cad667b445f7bd72a93acbaa27d6ba20b63aee84d88dab2c238',
    'function.quantity_pointwise_sum_v1': '79c41523786f20075db246c7bef932a138ad5b97e560da7da8ac5b04669e7a94',
    'function.quantity_real_ast_v1': 'a5a2641e502e76728b35cfdcb953fecbae8351d3c8759223427dc7d5407e21d5',
    'function.scalar_real_ast_v1': 'bef425b01ee3e7c59987716968c61c1615b31687d91a447bd3e93f879d9a2414',
    'function.variational_quadratic_v1': '9081c510074ee2f3fd2b09b776fc89db5b5c3e3b88494737fbdfbc711799c652',
    'polynomial.scaled_binary64_v1': '75623638ac83b4dcd691794aaae77e52c705e25dfdf8e4cfef3591ec6a1b903b',
    'thyratron.ge_2d21_formal_v1': '2fe4c4f7eea64c08f07ecb8bb5554d91c4cf186db26cdab877ad9ff608141c8c',
}
PRE_SPECTROSCOPY_OWNER_137_141_144_07C_SELECTOR = (585221, '6d495f5e87d1a40dcbb32830ce691840da235c9b690b892275485f8a7a0f9146')
SPECTROSCOPY_OWNER_137_141_144_07C_TRANSITIONS = {
    'core/python/scientific_reference_library.py': ((23723, '5cb64224c5c06a7ff7da6fbc4a24818aa3d6f6deff40c858d8b3fdf52eea7e76'), (25518, '596bca8439f9a9ea7356bf6263a27622394d9528b57a4878bda3b2fb656a5a91')),
    'core/tcl/scientific_library_browser_v1.tcl': ((127523, '615211af469f5023a3d15631bf186dc6dc718e0bd13d28c73ab3dcb71213fcfa'), (129781, 'ccc4a2570b86685ed5e0597c4e416cb5fbd53dacc413121bed8ff029060f601c')),
    'core/tcl/scientific_reference_library_api_v1.script_bridge_policy.json': ((30763, '72f03604be25ef0f34e646dc851f98329336e7582897e68da21dae7fb7324c76'), (30763, '0b3fd1e641f0a6c15093e3d0a5c92d1c9f8909a9b938b4a9163e042ee4338910')),
    'core/tcl/scientific_reference_library_api_v1.tcl': ((15079, '9df3578958078543fb0449d3c9f49a837765d1de356c6b1076ce4d1c817eb815'), (16106, 'ef2b360b3eb5f5a0433c7be05f5b47e99421e5be08d27bf1c0625f72adb27594')),
    'core/tcl/scientific_spectrum_api_v1.script_bridge_policy.json': ((7476, '3fe0c99a488a7387ec8f23a19572197d897102b0ac3b69250990b8457465a619'), (7476, '3a39f09303eae0681b2a36ed0d4131cff755e053aef4c3be5dd04fa4edd8b1e2')),
    'core/tcl/scientific_spectrum_api_v1.tcl': ((8061, '4f9c17549f37f290fc2f72d2dac3166a9908babf68fa3db35145d47250af2c0b'), (8669, '6fe1337458102dfe7ece6f949b67f47fd78fb18d814f64ac524cf854e24a98e3')),
}
PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG = '995bccaf5eb294d16437702e1225a854a06178aa9f5919b42330cc3cfb8284e4'
PRE_CSV_SINGLE_ACQUISITION_D54_MANIFESTS = {
    'function.accepted_polynomial_v1': '06521eec6890910bd3edd1fa7f8d44e8e68ba5fe6ba78bddef98e2e88e96347f',
    'function.finite_sum_v1': '9d3b6075a245b901b771fc5a07546d857b5e4446bcb9ae84d325138fac7790e9',
    'function.fourier_partial_sum_v1': 'fabb62b69316b32ad2e5ea5d0c254d5f8a8429ac2d04b0859d6ea3953de0ae9a',
    'function.functional_series_v1': '5b784c14d7ba70ba39f14aa5ad43c0a17bf2094b41c5d37caff8e8613e485f40',
    'function.koren_static_6bx7_v1': '70e2c8ba8ec51846d4e87fe2f51d870f4756df9d14c65a857ec846ed12c825a9',
    'function.laplace_rectangular_pulse_v1': 'd3770475c0157341b067e3db2a668676df9ce2e68ef6b5f7a98f4c4bc4c9cefa',
    'function.physical_surface_v1': 'cb34054f6c30cb5beb754121f6fb4876933facaa11e890162edca47da00fe63c',
    'function.piecewise_real_v1': '441cfbf28aa76a9afcbf2ef6711357926ae0cfa7a17c61ec6ad6d5ec218fc526',
    'function.quantity_pointwise_sum_v1': '51080696d1577318bb7fd1919e4acc8c6d0922142ba6f8349b7967c82acca4a4',
    'function.quantity_real_ast_v1': 'e38d3346240969c5cc69ab6180f30c3bb9bf44894d8feb6f532683e167cf04a2',
    'function.scalar_real_ast_v1': '416e20bebb426bee5d28a0be2e555290e77e0ec4e97a91791702ef2200be5478',
    'function.variational_quadratic_v1': '1f98073d3337c587ff1e6f1d0f9c9f065d77d06480a8b14f5abb939be3a76bb1',
    'polynomial.scaled_binary64_v1': '7b8d998e468d46feb9f53d5a1480c413b3daa56e787c5ab1d1369fee7cd85d64',
    'thyratron.ge_2d21_formal_v1': '5779991a61f7653ffc39c77317c15cdfbd0349a5312dbc6687b409d6943c32ed',
}
PRE_CSV_SINGLE_ACQUISITION_D54_SELECTOR = (589879, '7111570f0eb75d0171b8b2e401c1eb27b8992f38e43d022c599097e4c1d5e748')
CSV_SINGLE_ACQUISITION_D54_TRANSITIONS = {
    'app/legacy_session_runtime.tcl': ((9708, '14521481d00adb89ac458c71fddee3e5482b5279969389ed9fb503f9839a7d6c'), (10047, '4f24becf22aec7e59a5567e94108ee2862d7af8c475c9c3bbe3ff6c6cc4a06bc')),
    'core/tcl/module_api_v1.script_bridge_policy.json': ((7217, 'e2571dc93d534e39e4e9e031806ae2d61047b573f25cc033c4bd38be99218031'), (7217, 'f3757fb40db378444c01f4d6b58a2a207bb415be2bdd88f0de29ee2513f83a22')),
    'core/tcl/module_api_v1.tcl': ((364698, '94f5cb6149a42a93db53eba4a97484069599e702705e941bcd6a98df71549b18'), (368938, 'b7a7ff4b60ea3361c3064623610891fd632b4155ec3d50227651cc6973fce5bd')),
    'core/tcl/native2d_canvas_api_v1.script_bridge_policy.json': ((104273, 'fa1eb60b726e0113561b9e07ab7e000f158971b9c8ef05f06d5ab4a2c0bbb889'), (105319, 'ab287cd72675870dfebc1c2de7a7c39f068431834d936e7d3d51831cdf5663cb')),
    'core/tcl/parameter_service_api_v1.script_bridge_policy.json': ((41626, '5207fd26a0e17833861ce6551c871bb7f91da2f0bc7f7f69d81578248fe2fb8c'), (48937, 'cb0f00327cff52758836273292fdfac5995cc160862e91d8a7c3bce65616d684')),
    'core/tcl/parameter_service_api_v1.tcl': ((22927, '5de629f4f5a61dcd856bc8ba9cd4b3c6d9a6349d247edf135388a68b40bd9514'), (23562, 'c7dc7f6a35411e0c4097e284f261c128fb7bc98344abd98a0f1d3e69ff26309e')),
    'core/tcl/project_experiment_management_v1.script_bridge_policy.json': ((18051, '2c9cc20b96cbfae12e58bb2099ad3ef52e7696f4d87163b7d42e09711226d545'), (23771, '340cf391db1c492d6d6942459d41cdb4e04e7be11bf748ac5b32135d50e93cfd')),
    'core/tcl/project_experiment_management_v1.tcl': ((49033, 'd1f1e9037e11e9998eaa8770af9f286bdc9f370a21a05eb2444dea2acb1539ef'), (49219, 'cfa1c9a4c9b01bb645f0d29afa4e678b1d7217c3e7c201fbe710f7191d5f088f')),
    'gxtxt_pipeline.tcl': ((31092, 'e1bd900cc2d34039ddcc057290b0580a5d7b79c1c25624d84eb5692db6cec66d'), (31110, '9d674399b0c65f3d9722288b37a5552a0dc64a03fa5e91c507565a278d4ee0c2')),
}
PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG = 'ce3cbcfabd32171673ae4db1e32bde14b0691e74c0b1118763aeeb378831bdc3'
PRE_FOREGROUND_WATCH_CAD_EAB_MANIFESTS = {
    'function.accepted_polynomial_v1': '7eccd635c2a36bbad805d2387d7b2ebf75b88858ad53f413c819134ed8c1c5e3',
    'function.finite_sum_v1': 'aac748e6ce55c5ba6f995ed613488c6b570e9fc3391097c39a4aba31599069c6',
    'function.fourier_partial_sum_v1': '39d0c36fa705e7e48728959c0dd3eee57ca272c8441ef65d58aac4a869942d3c',
    'function.functional_series_v1': '55f4088725a343e9df405eeaa90dc8bfad2c7c6e254c892469908c8fe93072a9',
    'function.koren_static_6bx7_v1': 'fd56bd6fdd1b4b8b1361b1c72fcf045db025e6394218ad289ac19912a7cfaec7',
    'function.laplace_rectangular_pulse_v1': '788fbcda3464ca1b8e9d73441d6ab64db8c298c7d22e7048f9e6fd6a2a438f7d',
    'function.physical_surface_v1': '0fb08f5bbbb4f256195151829f2e6817905b3cb529e9efede2a38ed52ff66fe4',
    'function.piecewise_real_v1': '605abff4cb6162cb6bb72de63aa05152f1bb5923c3a36d84fe1f9976e854b01a',
    'function.quantity_pointwise_sum_v1': 'ce996bf03a05e628aaccc3c75b6a58296be303275dd92d031d8236f17fd61e35',
    'function.quantity_real_ast_v1': 'c5ececae14f43c955556c184a45b8f18d415ef8e9344d45b4159013ce70914df',
    'function.scalar_real_ast_v1': '79131dda5bddd5e16e4ab4a77bae5c0bd3173c9261f589017701f8c850f3ae90',
    'function.variational_quadratic_v1': 'ace792e335227a63c6ea6f23d4c592d1e0b70bb2b93bacf2b1a0700cc1517d9c',
    'polynomial.scaled_binary64_v1': 'd8170308af1c6c724d14cef14f607e465be7c2cb783117f2144ddc97ab00e95e',
    'thyratron.ge_2d21_formal_v1': 'bf121153a927dc4a755fc4e7ec7e30d999766244c1b1cdfbb7ab33e7b9aba509',
}
PRE_FOREGROUND_WATCH_CAD_EAB_SELECTOR = (594932, '2d63643f3cbbd93d80cd025c9cbda2807c2de34ff7878133efb9cc0e601527b7')
FOREGROUND_WATCH_CAD_EAB_TRANSITIONS = {
    'core/tcl/dataset_plot_source_watch_v1.tcl': ((24479, '2198b9fefd6b9324d5479eac7529fd733ab56f35d519a1666e0db3576cf97a03'), (24599, '395655ed4b3d4b22123961e82d4e0187bab7ced2986a2150b75a1530ef9fbf7e')),
    'core/tcl/viewer_gui_workbench_v1.script_bridge_policy.json': ((2669, 'bd9334591f6687b5aa43cf959df675fbdf73f81abff12f24c89d6b238040c337'), (5090, 'e13cbd60bf38ae395194fd2cfeb2e159c5cc3168497f22d7fbb0265c8b54dc8e')),
    'core/tcl/viewer_gui_workbench_v1.tcl': ((22006, 'fc9c280fcc52470961a8b105d9b0b9ba76d4c95dc8cbfabed114cf1b61d9d386'), (22222, '580f41d54fa99e54dd3885fa2f05b1bd67f0358ed8b7ec68d9e8a3f6a08177f1')),
}
PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG = '5ef5d8f46d89052326c9d352ce10b2922a67d17d4430a7e74c019746ef651e44'
PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_MANIFESTS = {
    'function.accepted_polynomial_v1': '963fc85940c1c90de267661fcce89293ac684a29ca650ebc9cb2f6874a4f1e35',
    'function.finite_sum_v1': 'a1623cd87ac1a8795a601c72a1b156702c927d1fd822a4fa31c7d5db9bb13ee2',
    'function.fourier_partial_sum_v1': 'bdc271447d6110041e7bd9e03a1fe66135edf4a65c4f27932d23ef0ef7dd6053',
    'function.functional_series_v1': '03361f7a96f79184c16ae7f0544fb10e04f24ff6ec53b92c4e48d4c50e25e03d',
    'function.koren_static_6bx7_v1': 'b2f0180f63333920547644d85bbf8882e6ac12a1538f6e75f7afc057e23c9db8',
    'function.laplace_rectangular_pulse_v1': 'b13bf38e8d06858417d0d6fef734658ee2cd3eaaf4ce6df65c58c61027243b42',
    'function.physical_surface_v1': '47f53a9b508aef6601cc278704ff0985c3741edbd54c59d2ec3960c12e34e3ce',
    'function.piecewise_real_v1': 'd69559180a5c82787da263f343235646f2e8390fc95624f7d2fc1c59c42f7eb3',
    'function.quantity_pointwise_sum_v1': '35a2c49f9ceba7c9bb0318332715e9bafdeaeafb896a79482b05851f6dcd40dd',
    'function.quantity_real_ast_v1': 'd26c0d8561a15dbdbb2982cf398cea17b847b96ef884b483e22dd76258d49297',
    'function.scalar_real_ast_v1': 'b949fa7a742618823c2c0d9b85f93e1b10fbef56bd479fb9d622c0aa86e1709e',
    'function.variational_quadratic_v1': '882a47f0ad1589a7d9b252436a400c5c13573232a5f85c2f0a6f8359d3fd477c',
    'polynomial.scaled_binary64_v1': 'cc59dc502842201e9fb778493a1949be42642bdbb198632737abe6402b06bc73',
    'thyratron.ge_2d21_formal_v1': 'acc31109f24e4a5b0d432d721a185067672e1051e2f390b38da43db511b702e0',
}
PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_SELECTOR = (598700, 'fb3b091358a3d71dfcd6c0ac225000ba61af3f4079ef0383d83b13474e74f23d')
FOURIER_ALGEBRA_OBSERVATION_ACF_TRANSITIONS = {
    'core/python/gxtxt_algebra_samples_v1.py': ((22945, '1754346a68b4b131270a933e0e5a35f90b1072742ab44a66b6ef680e24b60aa6'), (24413, '51cdef3b6c1c0b2aba51965ae5bf4dc6adefa1b723f0a9cdea29f4c19bc871e3')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((16723, 'a1c7f4a98c12fab5e0e839a4150264e5f5099d0f1f4e2b550bfede2534b5c0c9'), (17623, '06883a74fbf92b7a2277e4cc0b23242411189a1536a8c534b6cddf45383b9014')),
    'core/python/gxtxt_fourier_evaluation_v1.py': ((5883, '9f2da0e2bf9a1ef2031856827d47d0f890fa280390a64b0e87efb1279eb11a36'), (6106, '86038455e5f382b683f4aead3579aa546af16321a7fb01d3c410f4cc0cc737c9')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((182239, '18727762168aa7e1c545eba2d4ece9d4b8c29d667a5f6c15fd5eb0e23dd9620f'), (182239, 'b11ce20466025cb8c8ab8f2fde59a1fdb2ac1e90a124d1d6da04d45c6b6e5d1e')),
    'core/python/gxtxt_script_inspection.py': ((40908, 'c7ac8662061813f455f29a9ed2eefd71b9dfb8099f38dc4ddbe8c286158724e2'), (41578, '3da8bb754e475a145ac8354b8fac64eca0c9e0a80e7bc1eb64619be25c0406c2')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((554690, 'f70664c5b5083d53aa5f6adaec3cdf6fd6ee406411ca356dd12a678b5400f1de'), (554690, 'b5c5194efdc8f98bbfb0842fa6248ec515a056df34c39f09454d5de2d0925714')),
}
PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG = 'a8194434262fb2ed4cdfeae8f346904116cf4fe7da38bc0469d6ec03da78df3b'
PRE_BRIDGE_CATALOG_RETIREMENT_MANIFESTS = {
    'function.accepted_polynomial_v1': '0c0bbc5b8c72d1b93c5938150566bdb62adddf0adb5ef34ed704e740bf9d0610',
    'function.finite_sum_v1': '14ef7a970674637355a23f118576b192b174ed32f330a98dfc42ec24753d104c',
    'function.fourier_partial_sum_v1': 'd2e9dc409e7055a562c5872aa54e86d7947128bd34651f133b885612ffb9beb3',
    'function.functional_series_v1': 'ce06e26b2263c656777ba304755b2a1f6fd62f2c2c4842d7eefc16107b4e1b58',
    'function.koren_static_6bx7_v1': '8647043f268ceba87bb28341dc336d69441aad8bfa9de43dc512b18dd2e156bd',
    'function.laplace_rectangular_pulse_v1': '53d1242ac8fc51d6b2893dd2fe6c0194f8d6342caf5b372ddfef836d00056c2a',
    'function.physical_surface_v1': '5e0c166cd3f4c85a1b8e4e76a9f31e573e97835f62e47d800dd4aa06c18e311a',
    'function.piecewise_real_v1': '411f199353ee3afd7eb82f8eaa28214b5b5d57e8d21d99f6546f02703acd44fb',
    'function.quantity_pointwise_sum_v1': 'bc53718b5bfc0e948b4ae74ea4541d8bd6ecbd4f2b348f04aa1f467f67d4d9b4',
    'function.quantity_real_ast_v1': 'c7d065cb8cccc83bd9ee8c2aedd8e8009a102ee7b987ddc5e3477ad823821082',
    'function.scalar_real_ast_v1': '7614ff9215b006c20df69cb63eb18aa8253d57d01864a75ee9ec9908aeb1b68c',
    'function.variational_quadratic_v1': '20092407b08b36657a65cadf6e7f33658224ce322c4f2aa58fc9bf29bdcb0379',
    'polynomial.scaled_binary64_v1': 'c35f2263895a57b67fb5c718c9baee8ac2da1e1f72e2102bc0f963d835412459',
    'thyratron.ge_2d21_formal_v1': '1afb7786894eda3f0bed57611b0480f2896a66955ccf0a4584631ff043f45072',
}
PRE_BRIDGE_CATALOG_RETIREMENT_SELECTOR = (603273, '6b6dfa23262c357d7d9b83b5e7ee167dab18199b0a474f0dabc99d23942f48d0')
BRIDGE_CATALOG_RETIREMENT_TRANSITIONS = {
    'core/python/gxtxt_script_bridge_server.py': ((74295, 'd93ddfef4264143622eb3696171670cae76252aa447076ed55a5d7cef66a5cea'), (78346, '42f7673e7f0b5d21f0d204b70d96388a4e5ec93f96cb8bc40138b392d2cfb48a')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((22825, 'e65d54a06b4239ced89c7687bc4c90d8a7d0a1fc5344264dbf882314bd785d77'), (23577, 'e6890af8b83b5b9c30cac3a41b2f82a011f6e41a8e4839a40425078d8ba14e42')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, 'a703ae6e087ec9798d7f009a4c5c40c69bfbba4d84a07771f5498740df1cc695'), (14312, '1ac560f7bf57e5121a97b9ec544b82862a7aa6c7b0adb96bac091bb891d40693')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, 'a703ae6e087ec9798d7f009a4c5c40c69bfbba4d84a07771f5498740df1cc695'), (14312, '1ac560f7bf57e5121a97b9ec544b82862a7aa6c7b0adb96bac091bb891d40693')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((35574, 'fe983b234648385d8b04a47b35577caf792b8672ec41ce83d78e32593faf3493'), (37072, '557d268df59acbd97cb3223bb9aaf5e9e9ffe4e54a58c474f3283bcc3b294b7e')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((76113, '87c34c516b64d6d8949584083a75082efeb6f87583f74f1ecee424ffd0349d6b'), (79858, '92f4e8f27d4da5ade25a1481591f0bd5f8d6a2e9ded59ee55cab5eb52d351b2c')),
}
PRE_FOURIER_ILLUSTRATED_HELP_CATALOG = '5ed069e404072291404b27558bb37a8a2163cfb9e64a7daefafa2367ca78e655'
PRE_FOURIER_ILLUSTRATED_HELP_MANIFESTS = {
    'function.accepted_polynomial_v1': 'ce2355a9a3d5f29640f7c08fdf494c414293e45aebb8842f1f2a70713598658e',
    'function.finite_sum_v1': '84bf8068cdb25369f71e82e567e0550e0fb260a56d06addef7517afb4e2e00df',
    'function.fourier_partial_sum_v1': '7040d6d6d5daa32fa28f0aa8c68ae32fa6174d24ec0b9990c0d49becb10e5602',
    'function.functional_series_v1': '26d8a3ff288e90eac6569d10f9aaa7a40674c799aad52b829c11efb886889c96',
    'function.koren_static_6bx7_v1': 'ebd267b02e6782bd13a7ea53b23ed376715abfd63a043db107ecb397e3208d7e',
    'function.laplace_rectangular_pulse_v1': '0836f56939d1ea010b7700efe39d8c3c87a28f10b4e4f2e4aa8ef101d06a2f79',
    'function.physical_surface_v1': '8a83300e3fa6c5ae10c0688c0f3072664d1b2ac32e7ac4e61fe9702dd459a07a',
    'function.piecewise_real_v1': 'f70d4c7d8c71a8ba1a2d9266c30460996b039c3fa1841311e3f617ad804f6b19',
    'function.quantity_pointwise_sum_v1': 'b5435b43f3733218fbdb3e3688c850c285a3178c0d9f9795ed85171af9c24072',
    'function.quantity_real_ast_v1': '5ce1b9f8b1a715d3677ca4ca73b432488709b705254c9ce30680cb15adbfc316',
    'function.scalar_real_ast_v1': 'fd0a7992960d985e76aa1c9ec0e7414f449becff2c10fb6ec0b55bd64f9cd460',
    'function.variational_quadratic_v1': '473de908501418f12ab96d6934a1ac3f4169c46931803af76b0e26696a09e62f',
    'polynomial.scaled_binary64_v1': 'd555caac4481e34cd31e181a91faeb15ff995357c9a37a4c7f0bd882f7a14cdf',
    'thyratron.ge_2d21_formal_v1': 'cd472b14998ebe0c4d91a3b7a901616bbb0db46f1b41a35fd2774f73a81a2eac',
}
PRE_FOURIER_ILLUSTRATED_HELP_SELECTOR = (607779, '7f18992138794ff5d644c1c320cdd0f234a567cc1f0ebd465e98ae375a8e8b02')
FOURIER_ILLUSTRATED_HELP_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((9877, 'cd0328cbae6ac8ca7116ca531864f3fe7272f3045bc4fa2b9d79aea7584e3113'), (10537, '26017adba9faeb6881363417b85665cb796a57f6620c291b310d850fc50b62ce')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((9877, 'cd0328cbae6ac8ca7116ca531864f3fe7272f3045bc4fa2b9d79aea7584e3113'), (10537, '26017adba9faeb6881363417b85665cb796a57f6620c291b310d850fc50b62ce')),
    'plugins/modules/viewer.mathematics_explorer/module.ini': ((23286, '8d43fb7992d1c7c1966118224b65fa40f126a79f36474d9221a6b732c761317c'), (23308, 'a51ae62f14ec9542c7ebcc2aa5f2e677a3fb5dbd323a55b65f602f4bb8ad3b89')),
}
PRE_NATIVE2D_STAR_MARKER_CATALOG = '0fba19d9898f1542ed8843b8e7ef91d68bbfd06e6406b8291884720f4c991442'
PRE_NATIVE2D_STAR_MARKER_MANIFESTS = {
    'function.accepted_polynomial_v1': 'a38497f589d71a63c97dff3139a52721dcbb609e652dfbc627ef216ab3d28df4',
    'function.finite_sum_v1': 'dce013fe8a7f9a30947d4ab21e458e733dc41d61adea277dcd13809656f5db44',
    'function.fourier_partial_sum_v1': '32059363cca57e672c193f723010b951767bb215ce62eee00ed11ee615e1da46',
    'function.functional_series_v1': '05a4cd88c4d41ece26460330fd96fcd34f9ce228f0a144e9e6b1440de0d19d37',
    'function.koren_static_6bx7_v1': '2420a27967267dd289b7db6b7c68aa9197bef44f24f13906a2c442282b08be24',
    'function.laplace_rectangular_pulse_v1': '4449601f1ac8d1e54d03deac4fb5bcb088d3cec7a21ea195dfb9babd94927a04',
    'function.physical_surface_v1': '7358024221eb63c9a35d34f07f6ca24c7bf2779e32bf5aee84a74ccf7e361668',
    'function.piecewise_real_v1': '4056e3c13877dc39691047ab08d1f10158bfc8a4d6f36ae6ecc3cbacde525ce1',
    'function.quantity_pointwise_sum_v1': '246fe304153217bfcddc6e32ef121b79c7dcf5951bdca0c36aca2404e3d64b8f',
    'function.quantity_real_ast_v1': 'aee557d974a2f91aec02552a3d5caf41dffca0ba20ce96aae2f17da8d2ac0a6e',
    'function.scalar_real_ast_v1': 'd5c91d18cbc01e7afed27757393714b1b371a23cec8db78fea109df2e20da6b8',
    'function.variational_quadratic_v1': '964ae4ebcd8d933a4e0ba7cc98470cc126161057f744b586e82faa7182ea395c',
    'polynomial.scaled_binary64_v1': 'b237e56328d7a6caa6ee0fe30ac6a7a1c0e19814e17bf051e0db39c50e6807d9',
    'thyratron.ge_2d21_formal_v1': 'd6fc88c4812aa035ccc4da81c5bcbe46ed11f261e6c0333e21ab46c85eb348a1',
}
PRE_NATIVE2D_STAR_MARKER_SELECTOR = (611578, '1beeceae4739cfc2eaf54e20bef47d89a9bd497b80b5d26e20e05648e5943194')
NATIVE2D_STAR_MARKER_TRANSITIONS = {
    'core/native2d/bin/gx2dtcl.so': ((1800872, '1249bf591c98c5e90b30f3a92f2636648a35d6fd885d92f54c85084663ab69b7'), (1800864, '882e2c8479ca8fc8e13ae70dfcbde3c38ba442339004ab638e6bd6bf3d3159c4')),
}
PRE_RLC_ILLUSTRATED_HELP_CATALOG = '84f263636eba30456f416a1fc0cb4593fe24e0fe0145a35784fde98b1612622a'
PRE_RLC_ILLUSTRATED_HELP_MANIFESTS = {
    'function.accepted_polynomial_v1': '88396504a4d51397057b9b24c0a5a82ff95bfb3fca35edd5c1e503a560d84a7c',
    'function.finite_sum_v1': '80207cdbb8e3686c2fcb32f5ccbd093e6edf7cb808fc261ac956455e16a39330',
    'function.fourier_partial_sum_v1': '15b63ce10cb587c95c9277e0ab9cdb1c3fd7fc123822a1ed28cce99359a3a5ac',
    'function.functional_series_v1': 'c72d0d904e351c514fcee9dbb877dd67d9785e6c2a79291bbbe873f7a1971f92',
    'function.koren_static_6bx7_v1': '9251b42900fe3860d2a3c82f5d391f9c36e05bbd95cf46421f9089b42510f081',
    'function.laplace_rectangular_pulse_v1': '0112dc1e04b2d4cb1afe3a128df8fce92b388610d0a06ebdc946c9c070c44e89',
    'function.physical_surface_v1': '5b83e285bd13ba0ee3bb36cf2b89a237ad11ad3adc097c33eeb72a21abb3130d',
    'function.piecewise_real_v1': 'd1a298718de2208c1c8559641cd9d57b2514afedd4b47286efd24f3a7d68349b',
    'function.quantity_pointwise_sum_v1': 'c3c3498ac7ca4f259a63e9974b75c6891c792b649489d3f217324a5006d45f1d',
    'function.quantity_real_ast_v1': '7b18dc8772afda60d3c1dd886671b9615d86f58ccdb9ad4e7ee6a27fc11530e4',
    'function.scalar_real_ast_v1': '8de5093febf3f0553f64b918e07559073c74b78d181be0f274765fa2cb688d62',
    'function.variational_quadratic_v1': '874c1ff9de2e8f75021823a2290aa8b1d51bfd4698787d19c31df9ef46c9e64d',
    'polynomial.scaled_binary64_v1': '7d5909b435261fb890df620e25b1f3fba43aa8dd47125cc9cd963fcba31296e0',
    'thyratron.ge_2d21_formal_v1': '38d3219af81905e33d772e3d777d2f5ecec16721a3ba03ca2bc117c451a0381b',
}
PRE_RLC_ILLUSTRATED_HELP_SELECTOR = (614825, 'ae14efd76addccb8dfa61b2982c0660cc919cf2ce89cae305fae4ec136f0653f')
RLC_ILLUSTRATED_HELP_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((10537, '26017adba9faeb6881363417b85665cb796a57f6620c291b310d850fc50b62ce'), (11025, '56968a42183342929b4d9aae9009de594ef29b52bb8f6a3e1b191819ac836039')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((10537, '26017adba9faeb6881363417b85665cb796a57f6620c291b310d850fc50b62ce'), (11025, '56968a42183342929b4d9aae9009de594ef29b52bb8f6a3e1b191819ac836039')),
    'plugins/modules/viewer.mathematics_explorer/module.ini': ((23308, 'a51ae62f14ec9542c7ebcc2aa5f2e677a3fb5dbd323a55b65f602f4bb8ad3b89'), (23326, 'd44e0b2e5f9677d99f43946d3d68f1a6769b7c0fdcf46760871a5f77508230b0')),
}
PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG = 'ea8081903d762863d05f84e820db9a1ab009c83122274ac66920a8839704096c'
PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_MANIFESTS = {
    'function.accepted_polynomial_v1': '4e54ef1dd93423ea56ab335898992d532005cb383a278b1557bb76761e779816',
    'function.finite_sum_v1': '124bd5894f7e94539c63af5050d673c3f31a52b90e396abe8fb599d6b787de05',
    'function.fourier_partial_sum_v1': '91eccc84a9ddd53501f67d447ea27cd3c76fac626cf0af376811b1450bea7b77',
    'function.functional_series_v1': '7be04e2f16468c42ef7f477e931898f4dc52b0d7b24aa195a0da0ae03241a818',
    'function.koren_static_6bx7_v1': '85321b1e7e2d2b334889e5e3d864bd70c0885a5af551f191df43eb29c107e845',
    'function.laplace_rectangular_pulse_v1': '06eca9311de1b1cb4e03c3cc7367e64245f48cbff6922d6afcb28e12e065f47c',
    'function.physical_surface_v1': '6e93bae72dbbdf2aa0af0e808440540c413b9a7cd281d250f8c585481d666141',
    'function.piecewise_real_v1': '648ce75e7dded233a4716ab6c3e1e3ced4d2202275d0c2f19ea49fabe3000ada',
    'function.quantity_pointwise_sum_v1': '0e82f03d42b31cdf4f5adb70ba1aa869041f930e4dbcb5af465ac8a5b54f9fcd',
    'function.quantity_real_ast_v1': '96e4b0ae5b2c8815af237ee0b8e7c73772ef09c5918a6fd9e0750226834878b8',
    'function.scalar_real_ast_v1': 'b1f4d4170948d2fa70da62d84d5e7b64cfcbecf22c4f8a39fd98c8d5118f0ea3',
    'function.variational_quadratic_v1': '8d441d54c05483891e59e7281a09317e4af3b5b6c3d052afb6e48079461ae6df',
    'polynomial.scaled_binary64_v1': '899331e9dc9a0ebaabab0c48e0284fdc28cb0ec5ec0175ffa1d974e152a6ba84',
    'thyratron.ge_2d21_formal_v1': '3901f86952b341d6d0f6b59d98c55ac6b2f37d7dc8043866421c4b806ac4d4f7',
}
PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_SELECTOR = (618534, 'b57ae714d910b2bc22ce2dc2041c633d7b48b316c5bb6fb8cbe6daeba440ead9')
CURVEFIT_ACCEPTED_HISTORY_RLC_TRANSITIONS = {
    'core/python/native2d_scene_renderer_v1.py': ((17825, 'd768d37c225b7e3147ef922e5076e8f16b9ae0d4db81fff3310978a6677a6ef1'), (18812, '6ba5719775a9f13a6ecac0b099abeccb3d56711a6829516c1dbddc476284a7fd')),
    'core/tcl/native2d_preview_v1.tcl': ((18532, '937abfaba3e1588eaf35423fe5da7b1052d513558ae34dec9eb3cd81426b9013'), (19059, '1ded437e302bf9a907d9cb1d99c9be370436e0646dde1333287ac9d16e3ee67d')),
    'plugins/modules/viewer.dataset_curve_fit/api/dataset_curve_fit_api_v1.tcl': ((192388, 'c87ed9874a7c3c705e236d574818e2638bf30e497b3e66e0e31120dcf6b85956'), (197074, '3ae105b0013aff5ab06755aea25018b246a28ffbd76da1eddb2899e023294340')),
    'plugins/modules/viewer.dataset_curve_fit/module.ini': ((6601, '20b6bf0fa8bc6f9ecf391336ef7c30371bf30aafd84882097cd0e4436ffef1f4'), (6627, 'bfd7f91dc1bf0f090f483c88cc8443e9d0e184bd0db1d8d9f94e242ef3991b6f')),
}
PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG = '8ecdc3389ca0dbba1a5791d8dd6a485593fc54fe94536e600954615110bf8293'
PRE_CURVEFIT_LEGEND_SAVE_GUARD_MANIFESTS = {
    'function.accepted_polynomial_v1': 'b985d3573a29ee8d9799c5352f8b297015d0821d6a216351005bbe1599ef58fc',
    'function.finite_sum_v1': 'e9ac883514df4066101168e77d998999afc5331043647670ae068b44d92b8c26',
    'function.fourier_partial_sum_v1': '848aaf4074a582e4c96783e49ced06dc08f9973fbf4fb2f91176cf25383582d3',
    'function.functional_series_v1': '6016bf8794c7214df57f68a5b7d03d1cd5fd5df3a45e08201e6e380b1278b1ab',
    'function.koren_static_6bx7_v1': 'fc5a1600823d7ec35024e2006f96fe34300b9914aa8127b62c8387fef1e016ae',
    'function.laplace_rectangular_pulse_v1': 'e1c92636db4673832ff26ccf4d79dd43c84de625bb3858197988d3c1ecc1ed06',
    'function.physical_surface_v1': '4cdc901d61d178517179bb67863be4e6e24373d96e06f499b91775e7c5c915b8',
    'function.piecewise_real_v1': 'c46b112292c70c8d20ca0ee356e9afdd0f8fc832aa4f137b521fde3fb67c4147',
    'function.quantity_pointwise_sum_v1': 'a9009ffef8264d7d592707c74629e5f6fdc0909a896bc096428899be9371451f',
    'function.quantity_real_ast_v1': 'da60f23e4b3574504dcbd8a649df7bbb5b9d87c60e258aba90f62a8fcedad5ce',
    'function.scalar_real_ast_v1': 'e29bf59d0a503fc59501168d275af0c8eb3500fd98d8d67e14c7c92e802b4dbc',
    'function.variational_quadratic_v1': 'ffc48f3c04739c041821902ebee760cb3c68143b4c4ec9244ff1482e47653c3d',
    'polynomial.scaled_binary64_v1': '98647d48a15d145cd406588b777845d8382da4e4a921b143c5a0807c515b208d',
    'thyratron.ge_2d21_formal_v1': '53f723a4e5089cb242a85ea5d4537ca815709c2d31d48a7892b92cc1d028a10e',
}
PRE_CURVEFIT_LEGEND_SAVE_GUARD_SELECTOR = (622645, '6bf49fbeb5300a87c22f6fc07a241f6697eb86ab300617528e35c6ecea5918dd')
CURVEFIT_LEGEND_SAVE_GUARD_TRANSITIONS = {
}
PRE_STUDY_ILLUSTRATED_HELP_CATALOG = 'b2881f0535d8fe188a90d4d95a7680f0e21d290478314ce38f36e0eaa2ff6b6f'
PRE_STUDY_ILLUSTRATED_HELP_MANIFESTS = {
    'function.accepted_polynomial_v1': '3ca16e9d29b01098e573ecb8f59339a377c162311f8d6056d957f967b83ca25c',
    'function.finite_sum_v1': '6c94d94c24421c82e4a5f1650a21360a0e298874ece0aea7e9bd1e88f9ff1b00',
    'function.fourier_partial_sum_v1': '61bc2f21e5c224cb3962136ebcf192cbaab504dccf14a5b35d59266677c2e576',
    'function.functional_series_v1': 'c8e91bfeb2a94380d66aa49a682380b8e1c4f064f9a46f11a4d98029b330cd56',
    'function.koren_static_6bx7_v1': '312e2bbbccb727aa1aa2feb3ea9bc37620848b28714a9613f82b501e029e14f5',
    'function.laplace_rectangular_pulse_v1': '2c9627cd488520da6b2070439b3a92df23747667535e90d14c3a141b5105a7a7',
    'function.physical_surface_v1': '66e37c9fac22c66ebf240e8aca38f74fd22ade46c40b9f85382c9491bb15b968',
    'function.piecewise_real_v1': 'b9c823d600fb7cf26a41ed6301ae4f6e0e217d793b2f41debaf913f17fad50f5',
    'function.quantity_pointwise_sum_v1': '752bde07d1ad1a94ae48ce9e5eb129085fd6428b4843489fb5479ca54e2a4036',
    'function.quantity_real_ast_v1': '718790d944dc7d1e413452baa8a8cca16196ff7df3f90a6c6cc4c3161873b480',
    'function.scalar_real_ast_v1': '64fe8cf579f2d15cd2aa9f4127aa1ee7266f18173d03d40d3a35ed8ab4de716b',
    'function.variational_quadratic_v1': 'e9dca56188b7b7304bc948cf74ed7c046f6599b6af49697cf18cb2ddbf9284d0',
    'polynomial.scaled_binary64_v1': '15258f59a72316808153cd08c1c42c67409112dad1025c93d294e40d64f00ccf',
    'thyratron.ge_2d21_formal_v1': '17bb5bcfa20935f783b8b2afd222f514bea017f0ab1debb682dd8cc83849face',
}
PRE_STUDY_ILLUSTRATED_HELP_SELECTOR = (625834, 'ceb4287bbcf18662cf299cd08db4b3ecdfa58a4a01476e5a19488313a978575f')
STUDY_ILLUSTRATED_HELP_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((11025, '56968a42183342929b4d9aae9009de594ef29b52bb8f6a3e1b191819ac836039'), (12227, '04ddefc13fa12a80dce0180dc171509c92237aa39da29b95af228ef9849a107f')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((11025, '56968a42183342929b4d9aae9009de594ef29b52bb8f6a3e1b191819ac836039'), (12227, '04ddefc13fa12a80dce0180dc171509c92237aa39da29b95af228ef9849a107f')),
    'plugins/modules/viewer.mathematics_explorer/module.ini': ((23326, 'd44e0b2e5f9677d99f43946d3d68f1a6769b7c0fdcf46760871a5f77508230b0'), (23397, '625fe9384bc09bbec4f61fa1891ec70d200e235681252ee75febcabfefe3535c')),
}
PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG = 'cfb94bb4f8fa5690faa7e696e42da7485f8bf0cb5777f4dfbf5adf7584b3bcb8'
PRE_FUNCTION_BROWSER_RECONCILIATION63_MANIFESTS = {
    'function.accepted_polynomial_v1': '348afdf44c26033f7cb3db0d81e13cdba15cf7f773e7f4914e0286e206a305d6',
    'function.finite_sum_v1': '45e0f7c76126930f358afe9bdd510b2178fd4c524082a35de254df578b191fbc',
    'function.fourier_partial_sum_v1': '76ed37776f5cf32f853bd68c0c0980f69b2e45417de76d4805a133954730c0f4',
    'function.functional_series_v1': '6474360ed47f032fcd52d34c80f7cd1ef32d40fa25e0a968227e5cac0ae8fc32',
    'function.koren_static_6bx7_v1': 'f8d3c1bd3d50bde2d9b758390aba73dbd765dcab00db4396f6549442ba57ea1b',
    'function.laplace_rectangular_pulse_v1': '9234e6fb7269fbb10c8dc3f382ca72988c43082c58b98e81e4d35f637c32b291',
    'function.physical_surface_v1': 'f9ab8ae5223d724afa50cf6d48b1e40b41efa31fc0ec443c3e06b7b4a46ae730',
    'function.piecewise_real_v1': '3a82ff913240aec5a20813ba41089aa49c797e40b60f86bf451136f263d15f57',
    'function.quantity_pointwise_sum_v1': 'a48f66d52eb7b4a714f5d7d0d1edacfc2f5a904833265014aa4c14514535f854',
    'function.quantity_real_ast_v1': 'e41811b536d4e3dfdc11427659880556dda4e5af047bfe71b3e8a33ff483798f',
    'function.scalar_real_ast_v1': '06b1e323e3ee7dd41fdec4e07b2bb1346f5938283b0983f6d91b4c0dc7e260b4',
    'function.variational_quadratic_v1': '302b7e9c27545deccc4c016a6a75d44279354d82b43d9398b888eee8a6424c1f',
    'polynomial.scaled_binary64_v1': 'e2b3ff2edf648751a0522aecb0399c5cc50e8801dc96f8f8e589d413f62ab50d',
    'thyratron.ge_2d21_formal_v1': '03b50e44ff5cbbce9ee32d1de83db244ff7e0dc42166ff4daf006dbfeb405822',
}
PRE_FUNCTION_BROWSER_RECONCILIATION63_SELECTOR = (629589, '1889f26f56462f0e344aa2f91bd29004c2a93ab7e56f8f772a3adabfb4196b3a')
FUNCTION_BROWSER_RECONCILIATION63_TRANSITIONS = {
    'app/dataset_page_actions.tcl': ((24546, 'ae2fe51fc6fc30faf779060051b62d5ed3d3f9d1d963c0cdac488098ef9e0e85'), (24642, 'fe0bf92e77b206e39ab18a535019c6d7c1b18519c95dbe2d97f07b322a0b4414')),
    'app/gui/dataset_preview_sync.tcl': ((17950, '169936a332ed9cb76dfb3e16d92a68667c56360c969341d38dc3f8497cf18efa'), (17988, '7e2e0f8b0dc343e6d9857bf58cfb250b97c259937776a3c3801327ff7c485c98')),
    'core/python/gxtxt_job_supervisor.py': ((155757, 'b1da7ffab33941266809a82dc18feb3b2b7711a54394d2a77a7dc5d509c843d6'), (155967, '0942cadbd3b350e34f5596845845b5034bdccc2566aba754dbd623cba9fa65a6')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((182239, 'b11ce20466025cb8c8ab8f2fde59a1fdb2ac1e90a124d1d6da04d45c6b6e5d1e'), (198581, '0adf09ac85a17d8b629ab8ac14eb4742edee6fa54337dc0e9aff694b4fdf95b9')),
    'core/python/gxtxt_resource_manager.py': ((64495, '8bff37f11bc7d20517a9b70604903681c5705efbf5e8db86aeb6ffe94ff80085'), (64665, '4f7d241aed1bf549178f516b1393f0a79c45a176c6fd8e80585909ba5d09bf26')),
    'core/python/gxtxt_resource_manager.script_bridge_policy.json': ((31873, 'c6b10d8888b6528fc88274910b7bc5be7f65ca00c49236bcc1316431154a6e1a'), (38580, '46ee3ed1b5f8cd13a49ac48b0f82fd43be978f254cd269bc4fce5ce78dfd0b1e')),
    'core/python/gxtxt_script_bridge_server.py': ((78346, '42f7673e7f0b5d21f0d204b70d96388a4e5ec93f96cb8bc40138b392d2cfb48a'), (78460, 'e84834527a222c8c02784d3914eeed2b5e4d7befefc6670badbba500a5534814')),
    'core/python/gxtxt_script_inspection.py': ((41578, '3da8bb754e475a145ac8354b8fac64eca0c9e0a80e7bc1eb64619be25c0406c2'), (50996, '0992740a38f14b3a9dcd27df401c9e59cda09409208188495db3e287235bc4cf')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((38717, '361b75f1f65a22a1f5364e623b96d199f055130580e58bec6b3b1daf63ede6a8'), (50539, '8adad4cebed91b567cf2061d6ceac9f70d8abdda8b4b36a5e67d0dd0009e0e25')),
    'core/tcl/native2d_canvas_api_v1.script_bridge_policy.json': ((105319, 'ab287cd72675870dfebc1c2de7a7c39f068431834d936e7d3d51831cdf5663cb'), (106397, 'dbdd4f239cdbcb6f6320c8e4c6c29761970002305afdf84ffda7e9c4b0b984ea')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((23577, 'e6890af8b83b5b9c30cac3a41b2f82a011f6e41a8e4839a40425078d8ba14e42'), (24345, 'bfaf8d8d4403dadd44af208db9115334a359f794fc7bd67bd1d3c29734c9abe0')),
    'core/tcl/resource_management_api_v1.script_bridge_policy.json': ((236531, 'c6ab248de426e5e62492a84a7192603d7a22d792c1cbcc62a67ae48179af8271'), (269156, '3e67ec4638a215c0cd7e56671522cfaaa6966e4642d711f21061e71638eb28a3')),
    'core/tcl/resource_management_api_v1.tcl': ((34594, 'fe7133657671c0e54e438c2680be21d79d59ec18dc41a1f1cc523b32abb82e62'), (34594, '019322321017cd007d6367936465ca04b4d338710a39c25b868aa352106a5735')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((268108, '5ebeafa273cd923a19a77591770123e4cb139d80a5972c73690c850c664e43cd'), (279756, '385c402a3aea774832ca804f2e9a09b76efff7ff43c05dfd823a05694657bcc1')),
    'core/tcl/script_execution_api_v1.script_bridge_policy.json': ((101429, '387b8351436f4196e2d2b78be7f7b0c861d2474a8ce7b62cdb7edaca42d5d175'), (111640, 'd121351ac97753f9873ec223594126ee6dcb7a39904b274aa6f103bdfe3fa98d')),
    'core/tcl/script_execution_api_v1.tcl': ((55855, '4bda95bf6796ba57e4a7f6752d9fd0cb49a812e445ced77e828be422a980c57e'), (56401, 'cd3ab8a3eb8f2dedba9915e2a224b5433c26e74b0129dc6035bad967681a88aa')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((554690, 'b5c5194efdc8f98bbfb0842fa6248ec515a056df34c39f09454d5de2d0925714'), (612523, '0543e989ac43e44a31432b57b20e090eff1dfbccef1d6698bb795f5ded494c23')),
    'core/tcl/script_job_api_v1.tcl': ((116031, 'd0ff487196f5ba04aae4f7f0e2e320fca3e18ead44bc9c80503078e455de50b5'), (116104, 'bdf4e23d57c2741026bb5dcba684e34779b4f567f7e3441b61629d501a191a33')),
    'core/tcl/script_job_request.script_bridge_policy.json': ((778, 'd23f91824991bd7c51f28fac719435027d797cc5fd42feb5d7e025170ffd9bf7'), (778, '19b3fa5d16a3782b151714936418a1ef54342a8ab08485a993eade295ca11ad6')),
    'core/tcl/script_job_request.tcl': ((20159, '9b260daa5e0a7d09789e3b2e0cfdfb66583c1e129e6667c61bf352d22d501643'), (20249, '75ce1d5835d1aa81615469dcea899a0867d4e52ef12138bea3e37691cac57a4e')),
    'core/tcl/script_library_host_v1.script_bridge_policy.json': ((49497, 'faecc79a9f39a580bffd359989591060689da3becaf5849f1072a188f24ddfa4'), (49967, 'dc7f8ef91366f7b8c872df36f29dd4b305ab2ec8a26510987061ce8099342568')),
    'core/tcl/viewer_gui_laboratory_v1.script_bridge_policy.json': ((36413, 'f0c5f821342dfe1f217d421cb9fb78f8b849be46bd7c917f3a9a5d3f936c3ec3'), (37163, '0441087c925cecdecf115da9309f64b34d1dc56b2164f91d50fd8ab1c907bb33')),
    'gxtxt_pipeline.tcl': ((31110, '9d674399b0c65f3d9722288b37a5552a0dc64a03fa5e91c507565a278d4ee0c2'), (31192, 'fb801a0ca8c8af6560edf3b625ec58f0a68df5dd1303096449525980a0942fd9')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((37072, '557d268df59acbd97cb3223bb9aaf5e9e9ffe4e54a58c474f3283bcc3b294b7e'), (38602, '273fc536cc6abdf9ac0ef1573a89ad4cf8e3b00c1505e9bc9228f96d7c012ee7')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((79858, '92f4e8f27d4da5ade25a1481591f0bd5f8d6a2e9ded59ee55cab5eb52d351b2c'), (83683, 'b9efb5686a439c95e6cd77e0bb25b651bc253ffa571322a256f867050e316a29')),
}
PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG = 'f3ca3017d2aa9d17a2f93490bbd5da3ce5c2c865d2fb4e0981f9519ce7f253fd'
PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_MANIFESTS = {
    'function.accepted_polynomial_v1': '23ce6e77bcadc15794744a1ec50df72adb7d1b109fcd3248597bea226cbe939d',
    'function.finite_sum_v1': 'e27da476ef03109807d40b327d8cddef63661274327a3ffac28f13a552aaab38',
    'function.fourier_partial_sum_v1': '4d280e0bf43870663d1dfee951cf6169ab00cbc82d5addf07575a3f67e8db0c1',
    'function.functional_series_v1': '325ced188fd78d0d6c042626fb46d4ce6a4f799aa99d911c5e29f6e8b6cdad52',
    'function.koren_static_6bx7_v1': 'a9f198212d6828255101a77baa6c3896c4fa4ec37a3d87233ac5bf91139b165d',
    'function.laplace_rectangular_pulse_v1': 'b32646474a0fd13bdac9f908d5fe2f0178a61ee09db9ed0cb882e9d070f11943',
    'function.physical_surface_v1': '635bf568fc3fbf2662dbb21647862445ca6dfac1a9c976835c276ea526e9c62e',
    'function.piecewise_real_v1': '6a038609c809e236b7c2cb40551dd5d8dc46bde4710dc155da0af1dffe52654b',
    'function.quantity_pointwise_sum_v1': '1de84e62bea13d8651b583b0933d7703dbaf2127edbf48f8dfd27940f9dd1b94',
    'function.quantity_real_ast_v1': '9a7e768c3fdb535e133e1bc7f42ed8d5ef52493d4add358df5819b67457859da',
    'function.scalar_real_ast_v1': 'e539838e07767eace2117c6e1e03d2e8d5d947e14ecb53f465b49295c8db7918',
    'function.variational_quadratic_v1': '9e0d72af01984b95e90905b016afd80685bdd4fd0e886d4919b38bb78cad7a85',
    'polynomial.scaled_binary64_v1': 'afdf62b01f7eb53be9a2cbd13aefb319b4b3252ac3d5f6b455dd70c8557a4335',
    'thyratron.ge_2d21_formal_v1': 'f55a0cf04a968c163028013935f1af2eaf005e212641c198d9ffaba59eeab64e',
}
PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_SELECTOR = (640936, 'afc2f0fa86656df9c8da1d6f9ac0e5847a2d8eb58dbdf65d91724563c92d46d2')
FUNCTION_BROWSER_SESSION_CHOICE_CA4_TRANSITIONS = {
    'app/session_controller.tcl': ((12809, 'cc6310edb59dcd10856cf2dc3686d918e47e6104f1e9de2107daab68cdae10d3'), (13417, '9d6134e2084e7486df6891e4c380f6a0fd1f5d8170060df6213ad1c59be3d618')),
}
PRE_METADATA_OPENING_STATUS_C86_CATALOG = '9ffa7361d707a3245bdaecc7c47e7c0c4d3084f2cf3411adc044826a489086a6'
PRE_METADATA_OPENING_STATUS_C86_MANIFESTS = {
    'function.accepted_polynomial_v1': '71873e898539b9044f8bc8be5034c1ae4d5e0d8f0ba2cfc136958cde718bf804',
    'function.finite_sum_v1': '92270e236c1fdbe6b98799bb3df3ca9e21288d1c466a6e83231178e1182344c8',
    'function.fourier_partial_sum_v1': 'ce60a156829c5704dac471ffdcf15f97a1b2c9ef3a26488772ed0e90238f2f83',
    'function.functional_series_v1': '72941e3e1f9c37436da2effe13e4ef01d0e17ee0623b75a0959a27955a1cfe0c',
    'function.koren_static_6bx7_v1': 'dec0c5ce0a31f6eee66094ae523500b95b457e99ff81a3e743eb6cbf1bbcf8c4',
    'function.laplace_rectangular_pulse_v1': '2b6d2a7f03d61e62ffee0a3af1fbcd70891a0531dd3d82be2328026009f0dee0',
    'function.physical_surface_v1': '5bf34384443dd3cb6b9fc96f728bac09fc56937123f4daa8313a7cb41ba840d9',
    'function.piecewise_real_v1': 'c4c122f1e6a5f3625878bc8bfd26b5c67af607a885226e0c26bb429e94f6b067',
    'function.quantity_pointwise_sum_v1': '505a886b9dd36bcf4fb9316d2bc59d0365773a178c8862ed122992369ff5df9f',
    'function.quantity_real_ast_v1': '74bf3b5b367ab4b674b75aec89deb77934a0c8697448ef783ee026c6c43413e6',
    'function.scalar_real_ast_v1': '105e6f8a49b0fef682098364c3db457848583af1e7e0d8ec3e6b67527547da54',
    'function.variational_quadratic_v1': '48881a24ce838a0d5efd68b516bea3e9377d7cf84dafe0d3e4eb8795a042dc74',
    'polynomial.scaled_binary64_v1': '812dac7ddd43f29503942dd863ffc3ed633cc6c9957e89cbac35c560d66e837b',
    'thyratron.ge_2d21_formal_v1': 'bfc9fda060d45a49b5a5dd05dcafcf622f91063eaa6b7234b8e60af7499abddb',
}
PRE_METADATA_OPENING_STATUS_C86_SELECTOR = (644522, '04338a9bdd869dbd2c449ef59df63d62912eae28994285ab2bd3e8cacadac60c')
METADATA_OPENING_STATUS_C86_TRANSITIONS = {
    'core/tcl/dataset_metadata_ui_v1.tcl': ((29918, '0dfa228efdc95aab274da26344b0b033cfcf05e40684689ed21ab46596eac846'), (32260, 'af16da7c112a230a30c27550b400f2f81c8bc0151bd51edddfd4695b21b33c4b')),
}
PRE_DATASET_PACKET02_30FB_CATALOG = '0da6894d1109262dc12b3931e81db053de61b8f8e9ef3756dab6f310456fb97a'
PRE_DATASET_PACKET02_30FB_MANIFESTS = {
    'function.accepted_polynomial_v1': 'a3b0117263c1c20a13d761727372a2b000b54e2109ebc1d4d17b1f1f3859c7dc',
    'function.finite_sum_v1': '9fcc054799c58c7f0f0d41e88fc319be3888b0c23badf430f9f229196a7f6aa1',
    'function.fourier_partial_sum_v1': '0a6e341d309e5bc960dfbe31a6d92e3375cacae3b093e69b0fcfb7e23714d6db',
    'function.functional_series_v1': '393db129237e518d84b1a0d0b602e57c656e0ac94d14abf8f9a35856cb0ec4a1',
    'function.koren_static_6bx7_v1': '3ef540f25c8448933287b8611c319170a49b94db2b6abfa3ba0d20627f594b8d',
    'function.laplace_rectangular_pulse_v1': '6cfdc734db13d3e30d731c6dcd0efa261b56a9ba0c38b2bd69bc434721b513a5',
    'function.physical_surface_v1': '9797351b386cf7af48eba6fd3a90279fc546e6947e81123e5f58a47369de0bc3',
    'function.piecewise_real_v1': 'a3c5c6e75f7123e67e53f15c9eafc049eb42289563c79547e488883024dd76da',
    'function.quantity_pointwise_sum_v1': '61cc3116b2ecfa7fbbcf89fcde4448fde4b8800a6f13a829ef4e5fd4dd9c5625',
    'function.quantity_real_ast_v1': 'be596ecc6864c550705af1094f1a586c2b9d2317ddd202345a43fbcc47ec0eb3',
    'function.scalar_real_ast_v1': 'b0008ceb38b4af28159c917738739f13cd924d053c138b368d8d377fc0815b5e',
    'function.variational_quadratic_v1': '847930b66fb3286e57232423e098d003b2edf936d8b3400dd3acdcbcb143408d',
    'polynomial.scaled_binary64_v1': 'a863b87089959ee07373547be41090791fce25c154ef5fdc7d1bb2f229a6de13',
    'thyratron.ge_2d21_formal_v1': 'd28dd98695601c282a67508ddaf201196c3e0c83e027efc2de2f6e11e749fc26',
}
PRE_DATASET_PACKET02_30FB_SELECTOR = (647933, '9e27c8c1ef731fe51507f9e132fe144f5dd768749f7c5770d283b892026eb6c8')
DATASET_PACKET02_30FB_TRANSITIONS = {
    'app/dataset_page_actions.tcl': ((24642, 'fe0bf92e77b206e39ab18a535019c6d7c1b18519c95dbe2d97f07b322a0b4414'), (24757, 'af6e1d9e49eb32b14a902175431a4663af469269d3ba919c1415e0186dfba8d2')),
    'app/gui/dataset_preview_sync.tcl': ((17988, '7e2e0f8b0dc343e6d9857bf58cfb250b97c259937776a3c3801327ff7c485c98'), (18034, 'f1faf70c9bed8b5b550b13f7bd21a95ce3a8c1cc4c36bd1a6a49e6d918924874')),
    'core/tcl/canonical_dataset_api_v2.tcl': ((72042, 'c9d827aa59613daa148434355e043697fbc02258ad44183f8d4a456c88320f3d'), (76789, 'b6bd81314c3f99c1cb437de05d41b0f4ddb9ec171bfa681d7346593ffbf82a87')),
    'core/tcl/dataset_authority_v1.tcl': ((32360, '5d8097187e6bc8baf046117e82b32b6794b31377e3a5a9b034a36fa76f583bc4'), (32612, '0963d79d0db9a3c95966dae70919a68897ad6fba11e2f1826d7fcd9effdfd3bc')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': ((26870, '6d6ee7a109d06994b427478300df81b660f075a777a7a47072acc3e8b2281525'), (28920, 'f8b06709d6da2315848fe20eff3c8f06e08617fc92d99ef8b92f665803f3016a')),
    'core/tcl/dataset_inspection_api_v1.tcl': ((52702, '57426109a1cca7ff24cf93ac1787e027e50f4cf0c1c4e0ec848dd4e503c41452'), (53092, '2abdcb203cbebc583fdda16c529c4693c6b69cc4eeab62d6084804e40b2c7a55')),
    'core/tcl/dataset_metadata_origins_v1.tcl': ((11886, '44d6f8804f6ea61abbf253d075d0406cdccb5133788dd13da28786c476f2ebf6'), (14816, 'da86c7b83baa72f5696e3671ea995aa5825da2b38be89e6bd0a8e1fdec78bfb7')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((44812, '767b9cf282d7dafbd051e31bf68d2298efe20a03c528b9e167e8aff6b33c3ee7'), (45962, '0296b0f0ff3f9d4710b8dc52a1c6e20ba0efae3cc633bff1df3fe899ef24c424')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': ((69206, '84d7f4734572e236a6bef0a4f05147aace565aab6a143ad8471789e8746c3f4b'), (72619, '43d54d653e66715dcd31c5e01b7b55683049bb39d68a9133ddea864218e2b7e4')),
}
PRE_NAMESPACE_CSV_SESSION85E_CATALOG = '31c226edabe754baba67f8c58ab5ebd78097a0da228d787233997062d25b16bc'
PRE_NAMESPACE_CSV_SESSION85E_MANIFESTS = {
    'function.accepted_polynomial_v1': '14c6f053bee4a2ff09373659a2d02ed609b5185b3621211cd2adf11e1a8466af',
    'function.finite_sum_v1': '2b271bc90094e9f3b778c527d7e507ed4339f7857e60a46ae137457b34fadf52',
    'function.fourier_partial_sum_v1': 'fbffedfc1287de6e2a6510a9a3d83577299a8eea154d984661cebaca992f7c6e',
    'function.functional_series_v1': '8ce0b088157b932bf1aa8c9b723ba5f998f2b6c67fdcd5c6b9de897977dd8cfd',
    'function.koren_static_6bx7_v1': 'bd986a1b74103e94ecf517904430790f7c745b5eb3ca213d1bf05223702c10e8',
    'function.laplace_rectangular_pulse_v1': '9386e0a84d211e37204da3b1c895cb654289cc4f6fc5559fc036dfa11f93f9a5',
    'function.physical_surface_v1': '62da0c879d6f329a511c36f744c06506fe98fedc7b009bca9c1124f53096922a',
    'function.piecewise_real_v1': '1057479cca621927c5028e6c7e502d11a644c371be6b617f9bee305ab197e9b5',
    'function.quantity_pointwise_sum_v1': '2b7db89e3a0045e27956e96455cbf7478b795d51b4b16552a6e81dd627d9cb73',
    'function.quantity_real_ast_v1': 'def2cfd838deedd2af1b86af19d691549625d3cf829a6ccaaa95ee250e5f9665',
    'function.scalar_real_ast_v1': 'b284ecefd93cd388811d9104868cef8d09a932a63c5a932961381774f3c3891d',
    'function.variational_quadratic_v1': '1d6009485e9065db85759e53e6137e58ba8fee5eb04dc122aeb42ccde3a4b1c6',
    'polynomial.scaled_binary64_v1': '9218142bcfdada2b925b3739ab8a154095132e37042579a2c307bac9c2e9410c',
    'thyratron.ge_2d21_formal_v1': '4af97f4e3856ede1b2eddd91202f03a2b258704ab2b22fc5336a314b20e7e844',
}
PRE_NAMESPACE_CSV_SESSION85E_SELECTOR = (652862, '96d96bbbcf9e1d828803b451801097ce1a227b9cebe0c763f2286013e25efdfe')
NAMESPACE_CSV_SESSION85E_TRANSITIONS = {
    'app/dataset_page_actions.tcl': ((24757, 'af6e1d9e49eb32b14a902175431a4663af469269d3ba919c1415e0186dfba8d2'), (25041, 'f111f38480b7a6ed778ccef3b3046237e5843128ca8df3eaedafd31874f57197')),
    'app/gui/dataset_browser.tcl': ((65603, 'fb532815ff736a55e0647b05acc2856ece3d4b7d0800f1d6a4c7c95626495900'), (65987, '58b9a78257e1a4865827896bf0af1fb2e93cc5bf457fe08f3b172db459e6abc8')),
    'core/python/dataset_authority.py': ((16331, 'd5d542a0171607032f6ae41e5db88bb12f1e2affff3ff894705063e969f890c0'), (23095, '9240143bbf4db1d552c858be024885d009cc90993eef4e05b2936fb9d39fbd41')),
    'core/python/portable_resource_v1.py': ((67432, '2a4780695035eb356321e6192f3641ad65d4d87b2337ba69ffeeeb9325b6363b'), (91449, 'e5103d9265e2f348cd858529aed4093f67bee18ef83bd2a0be756559cb63fb46')),
    'core/python/project_transactions.py': ((2894, 'e380cc77cca78c09eb8535a739ed7f1f300fa0a91df79f282491bac3210b5808'), (8419, 'f6904e07f362954ebb328cd4de19faa483456b39acfca658c31f23a06c7e5ee2')),
    'core/tcl/acquisition_handler_api_v1.tcl': ((163695, '66dc8c198eb3781fa0dd54f0d5b973fe87cc1ce2e77bd4eda0d9b59c25743696'), (164501, 'b13da39016dc9d4b5a23171dc75d6f400848a5cb5f3af6d8c0ba41d14c5be081')),
    'core/tcl/dataset_authority_v1.tcl': ((32612, '0963d79d0db9a3c95966dae70919a68897ad6fba11e2f1826d7fcd9effdfd3bc'), (33026, '57cf62b5678af9250f0f7a709a8db7d1b59fd71ce488e216ba8ede7ddcb64d06')),
    'core/tcl/dataset_group_api_v1.script_bridge_policy.json': ((20659, 'e703a98502d3c3444711f60f82a7d52b47b9a6ec1452bbfb2b55fd2d0a1476f1'), (22934, '5f36a6d4f2902ec92e48af2e61f02d33ddac594b958769648896b97fedf913af')),
    'core/tcl/dataset_group_api_v1.tcl': ((27609, 'ea7f98f4d8dfb72618c9305e4babc1e4313b47716990686144ea56ae73e0e01a'), (32437, 'bd3ecfcfa12c1bc5bb8a41fc1e4933bb893ac433a4d172796d76cee0150f4c07')),
    'core/tcl/dataset_namespace_api_v1.tcl': ((15451, 'bbb74702dd627858b80b3e1b4623b583f79e60a71e7a402f29b8226ee1d9d69f'), (19251, 'f54dfb86b051afd099b6967afdf27b6ce2c576a4877045bba01bf99084b35e8c')),
    'core/tcl/dataset_selection_api_v1.tcl': ((33358, '33a341a3323abaf83553409182eed4c451d7a502f42cc32262c99660fc8eaecf'), (34741, 'b59eb09adf47541a89673ef3b46ee0bc13e1f42f13dfbf60ff94791e46ece0f0')),
    'core/tcl/graph_resource_api_v1.tcl': ((14045, 'e2ade1e4264248d7313eb01b5e1f8e6944baa5caca7c9403dbfb4ecae62c34f9'), (13322, '0766c8840a485b997488eb3e2f637b4f0b2a4cda7b89a1c3cf9a9b15c25afff1')),
    'core/tcl/graph_series_api_v1.tcl': ((40066, 'b619ac1b0f6883b7002999f069a97a4093a69b26c7c96d441045a059e6f5654a'), (41092, 'c63d5d247414ccf77dae7ca4f4aceafe90bae38c7cc35195e8a394bed3e9f6e3')),
    'core/tcl/native2d_canvas_api_v1.script_bridge_policy.json': ((106397, 'dbdd4f239cdbcb6f6320c8e4c6c29761970002305afdf84ffda7e9c4b0b984ea'), (107507, '8eb7714f3a3bf3e04a666a8bb240dc5f314eed18c3f0e005cae78ebf98f1ce4d')),
    'core/tcl/plot_module_variants.tcl': ((112050, '66b9c1a1539a18860085ab275fc7aba343654fb5106a4b37cc03f55e1a3db6d3'), (113096, '91f2e5962945cf8a86a160163ed0cccf6d72cec6fd7212867942e6406474f665')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((24345, 'bfaf8d8d4403dadd44af208db9115334a359f794fc7bd67bd1d3c29734c9abe0'), (25001, '67c150a08f0cd4302d94fe00c63158135b0e0a9afbf0835e675cd5ada5f1f53e')),
    'core/tcl/portable_resource_api_v1.tcl': ((54757, '19971d220df460ddbc1b8fc1381c7c9200e6c7c54206560af18b8ed17f07b876'), (69973, 'a81bc31e265e82376db5acd75b8a82fc610e230f4339e4115b26e0f245132414')),
    'core/tcl/project_experiment_management_v1.script_bridge_policy.json': ((23771, '340cf391db1c492d6d6942459d41cdb4e04e7be11bf748ac5b32135d50e93cfd'), (29673, '0dbaecd91f88ee033ed32fb6bb4f22dd7f0e5b00072d6f7f7ebf582923b23e7f')),
    'core/tcl/project_experiment_management_v1.tcl': ((49219, 'cfa1c9a4c9b01bb645f0d29afa4e678b1d7217c3e7c201fbe710f7191d5f088f'), (52408, '65c60084e0082abddd0842099521fa1a095556b7174dc9a77919467eb2256246')),
    'core/tcl/session_inspection_api_v1.tcl': ((34638, '62d20e66a0549d7e880997f70b4187981037ca5be926cc860dd80825177f9547'), (34587, '54b25b833dbbfb94f62698d26508d6e540546dfe8609a0cb92d205aa5908c80f')),
    'core/tcl/temporal_set_api_v1.tcl': ((53426, '454626c7b753c592e3b8b9df0ddb0307c656e7c20227921c4463cf4a1a34f45e'), (54599, '5403a7206f0dae94ae80bc24e090f551171c6b92bc3b69b86feebbde84fd22d4')),
    'gxtxt_pipeline.tcl': ((31192, 'fb801a0ca8c8af6560edf3b625ec58f0a68df5dd1303096449525980a0942fd9'), (31414, '3b65a0f96df9bda991959053389fd2bcf05d502254d89fcacf2deaf2585fe2c5')),
}
PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG = '26382e2e125d50547f800e720b3169ea445110ca0f84dab86fdbbc9f326c9d46'
PRE_PROJECT_SESSION_GUARDIAN1793_MANIFESTS = {
    'function.accepted_polynomial_v1': '0c1f0af7d60f7a0957e337edc16ae100da183696b57e43e7f05733e6e22beb04',
    'function.finite_sum_v1': 'b6f9cdfa83d73d354ee4bfd5b24a017d5ae83cebe2258b95562f5f934735de69',
    'function.fourier_partial_sum_v1': 'e181ea0bb9c4ee10c236f3d07b73e2f023e2e0fbc9858e4f0c52a83d027b718c',
    'function.functional_series_v1': '03b7250dea99f32c16a6c7b1973e1506d905e76f67e5e493a0baf23faa0bd22c',
    'function.koren_static_6bx7_v1': '2410365df96a622770139fe52cdef92092a6535d4e4df47b1d3cc180611dde78',
    'function.laplace_rectangular_pulse_v1': '2fb59fd5b9cdc9f6b4b1974ec8da1a37a0e4d87c38bcb76ea4d0f86e9e9cfd3a',
    'function.physical_surface_v1': 'bbede492636f5f607eb7431a3f985424d3d984f815bf661773b980916d3cc8ff',
    'function.piecewise_real_v1': '07f2d219f947974f6fc98369723ac143292e96ddc624459646b0377bcb2eae0b',
    'function.quantity_pointwise_sum_v1': 'dbb37c010c475f89df5adf6d5012c37c130ec4aca66a4be500476ec17ffa0fa1',
    'function.quantity_real_ast_v1': '2249c33f4edc7e72f4fd2a958bdcdbe161a6b0b7604fbf426967dd728ae4287f',
    'function.scalar_real_ast_v1': 'b708cd4c648a43e946ec30a2d30e2326e6adc314684e9fd8da94146053617e41',
    'function.variational_quadratic_v1': '4c7ef3235c2e77c55fd80fb687bd20d7c7ae8f9281eecb0142a74797421298c7',
    'polynomial.scaled_binary64_v1': 'b5780e17bdb9aeab14737c26466187ef1ce1c009aad8fb453ce6cc6c93c8729c',
    'thyratron.ge_2d21_formal_v1': '4b9c5fbf522bb2d185be72a3c2d9d5e0db46a680daf5230de1329df6b497ab29',
}
PRE_PROJECT_SESSION_GUARDIAN1793_SELECTOR = (662483, '8575b17eabea38d48fb70733c87a882af97ccac9d1c689475973d5f3b8113d5a')
PROJECT_SESSION_GUARDIAN1793_TRANSITIONS = {
    'app/project_experiment_browser.tcl': ((42031, 'e2791ae9fb40a0f23f8463002276a36b1364c78d88a655bb48832dd7fd988d89'), (44608, 'd8b9a1ef6860f80eedd1d582a0e5f45dbcd8016e04e86d351124dfa480275c7f')),
    'app/session_controller.tcl': ((13417, '9d6134e2084e7486df6891e4c380f6a0fd1f5d8170060df6213ad1c59be3d618'), (13569, 'bf9068b4b0ac9c4c60892ebf5a6f0da3101de6ccc82b1eebf4f0e61621d835cc')),
    'core/python/dataset_authority.py': ((23095, '9240143bbf4db1d552c858be024885d009cc90993eef4e05b2936fb9d39fbd41'), (23325, '1216807366333fb2982b3bbb9cf04edf01e6d316878cfa4208ff857fd8279785')),
    'core/python/gxtxt_job_supervisor.py': ((155967, '0942cadbd3b350e34f5596845845b5034bdccc2566aba754dbd623cba9fa65a6'), (159388, '44dac590c0038264f175fcbbfd485910c07472fbf866257d3894117b5a97d75e')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((198581, '0adf09ac85a17d8b629ab8ac14eb4742edee6fa54337dc0e9aff694b4fdf95b9'), (214508, 'd542cddffbf8952f03e0fa84890845108c1c18dc3ee4aef0e1faafd89e5a36b7')),
    'core/python/gxtxt_job_worker.py': ((5648, 'c033be46ce0f7a4ddb31ae5cb21352871b3bb05d8ae4abdfad65eda8603a2928'), (7715, 'd75caee91357d5b4efc7138e1f6a5c499d2ec56d400425b7726feff6c2e63b70')),
    'core/python/gxtxt_resource_manager.py': ((64665, '4f7d241aed1bf549178f516b1393f0a79c45a176c6fd8e80585909ba5d09bf26'), (65492, 'eb6309a6246031207cb6dd10883f7a86486c1145b6702e2226561ba4eabd9990')),
    'core/python/gxtxt_resource_manager.script_bridge_policy.json': ((38580, '46ee3ed1b5f8cd13a49ac48b0f82fd43be978f254cd269bc4fce5ce78dfd0b1e'), (45467, 'ab17f3446eff985dcfcadd25a32286fc284d8452e4b4785bd92bc4876528c137')),
    'core/python/project_transactions.py': ((8419, 'f6904e07f362954ebb328cd4de19faa483456b39acfca658c31f23a06c7e5ee2'), (20954, 'd23cfa01e80b28ff69e77c793773a8cec8c189d16c75fae978404c9131baf492')),
    'core/python/session_portable_v1.py': ((31115, '403f57a177001649e9f0d567bb35f636d733cfa7ba493e0e1ed688394d1dbfcb'), (43771, 'cbe66a4ed2f2389173df51a4f8005531587e5b26bea288c19d6c5ec41502d83a')),
    'core/tcl/dataset_notes_api_v1.script_bridge_policy.json': ((2809, '2fc678e5e3c825ce87fba263abdd89b986dae6a21cef8630524c3936cfe9a395'), (3861, '91b2222854a95dbec758f531476e05b3cedfdf14a14c6b72cc42f4580e1cca5b')),
    'core/tcl/dataset_notes_api_v1.tcl': ((45757, '36a7a7e9670d3c173a24f6b47a30c6b195e4066586e63e8b4435109f25e951fa'), (48670, 'a643eed24c16e930ec6b2c01c876a58dd903244a8f7d420a43c901c2cfd30b04')),
    'core/tcl/dataset_variable_schema_api_v3.tcl': ((11738, '9cba83b4cef16654a1d2ea43fbfceb7b66a847c0743d6e1aa3908753eeb6d164'), (13126, '209530d9b37f623518532959f17837ea0754aecf8c83da4371638565a711a5e7')),
    'core/tcl/portable_resource_api_v1.tcl': ((69973, 'a81bc31e265e82376db5acd75b8a82fc610e230f4339e4115b26e0f245132414'), (70231, 'c2d6163cf73fbd973fe96cb987894b0fe9e4b18961314d23d86440a6716f5c2c')),
    'core/tcl/project_api_v1.tcl': ((28277, 'd09cd64cfdb6d22a6f7f3e6feeb390819e8aa1d0ba0aebdf6ec9ffe7ce66cd9b'), (28529, '29b11f21ae32b0eea3a7cc7cb63ff06d6e8b47938683665c310c13147995c308')),
    'core/tcl/project_experiment_management_v1.script_bridge_policy.json': ((29673, '0dbaecd91f88ee033ed32fb6bb4f22dd7f0e5b00072d6f7f7ebf582923b23e7f'), (35757, '9909bb5a6cbac3fb0b46a52da50c99c81c0995a32364bdbb14a68e9c6b259c1a')),
    'core/tcl/project_experiment_management_v1.tcl': ((52408, '65c60084e0082abddd0842099521fa1a095556b7174dc9a77919467eb2256246'), (59093, '415e2fbabcaf3565add2ecd46e7d5cf0314e0a852722cabab67f36cd9ded7cc5')),
    'core/tcl/project_gui_v1.tcl': ((27694, 'c4445cb77a4dd54bd6201c4d924aec91f5d237b9abceae308ffeb0fc32c23ec4'), (28578, 'e552e2c74cb7e5dc11d3268b86076899143145d541a5f82c82646d5f45cdc0c0')),
    'core/tcl/resource_management_api_v1.script_bridge_policy.json': ((269156, '3e67ec4638a215c0cd7e56671522cfaaa6966e4642d711f21061e71638eb28a3'), (302673, '79e8b4e2baa8f4cda1ac620cfc3767d45c4c0b9c4383f058dbbffea6f2fe3dcc')),
    'core/tcl/resource_management_api_v1.tcl': ((34594, '019322321017cd007d6367936465ca04b4d338710a39c25b868aa352106a5735'), (34594, '7e1f4ec0b0fa9f28040b70760c48f39ab618d0d005ce08b03dda794ac5ef69f0')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((279756, '385c402a3aea774832ca804f2e9a09b76efff7ff43c05dfd823a05694657bcc1'), (286501, '719337cf13f42ee2df8e1b44ef839f7cec65a2978c809569baebc90c0c7b76e2')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((612523, '0543e989ac43e44a31432b57b20e090eff1dfbccef1d6698bb795f5ded494c23'), (633245, 'f3bef0b9d8bd4b3241a3770c23ec5f136b2781977376edae8ecb2be90f90ea5f')),
    'core/tcl/session_portable_api_v1.tcl': ((11840, '2d6ec0dccfb1111ecf728f5ad20b77fb0335989ad35514b62efc38bf88165a14'), (12211, 'e22dc4926986384dc046938f84c76ae4f5cfc6c290385b01c6df50fe1c912de8')),
    'core/tcl/workbench_recovery_api_v1.script_bridge_policy.json': ((21693, '745760dff41ebc24dbb602026715fe03223fa5b080c4b8a42ad59331eee29429'), (24658, 'fa50ef2f8364d0c435e4075c28c456b45674790135b49a99c3f265ec1f47656e')),
    'core/tcl/workbench_recovery_api_v1.tcl': ((20594, 'e94e32c1d0445fb683963e61129fa3159cc03912521626b8be443c38ef5287b6'), (20664, 'c46d9cee64cc69aa5f29b0c0d5a07f6c53cddaffe69be9993cfb042769d3eab2')),
}
PRE_PREVIEW_RELEASE_EAEF_CATALOG = 'b072730b5ad09da1d6c2f6149de2718daabb3ff502e63cd4610a6f2802ab4e36'
PRE_PREVIEW_RELEASE_EAEF_MANIFESTS = {
    'function.accepted_polynomial_v1': '9e506429461e3dc2acdc8fa9c9a36a846951c627d8c1423c71f2a04fddeffbf8',
    'function.finite_sum_v1': '38a34a7e37edfa86b81c3a183c123329735f786642ee84a189eb9449bbf92d2e',
    'function.fourier_partial_sum_v1': 'e65e5cd578d6ac15d5398b912ec2d552b581814411c9fce8d51bf7c72630c8a6',
    'function.functional_series_v1': 'ff5e05ae4f47507af5603cbe8e57dbed45d07b840f8d106f4ec1a50c910a381c',
    'function.koren_static_6bx7_v1': '73f89fe836a0e21ebefba6185e91e09768004a6dc4d01d1f7b417bdc4d77e49b',
    'function.laplace_rectangular_pulse_v1': '9f11e3a95224b61f289e7764b133d4fa0ef06ec4958ff4afa5977db0f8827876',
    'function.physical_surface_v1': '7e15cf0f9b03f8a36b942ab670003f04f1bb7cce3bd7b2d6e92110402a386e91',
    'function.piecewise_real_v1': '9805de9072923a380f8317120c7eaeec8a07c4dc5e113a97103c8bb747701a07',
    'function.quantity_pointwise_sum_v1': '26d6e2a05c80197dd761df70ee911621423419751fc4fda201eb216e2520ba7b',
    'function.quantity_real_ast_v1': 'c28115c4b6d2b01ca7ef3dab7b4109b7a58cceb5b3ab7d0adff5ff45818d1ae1',
    'function.scalar_real_ast_v1': 'c866e17c34640655f6123e8a80fc84ee5ed8152a70349b48cd7abf62d53a83c2',
    'function.variational_quadratic_v1': '825dadd6acaa0c488125d5a341f9903b5fe5fea371c31ec7573f90750324ddbe',
    'polynomial.scaled_binary64_v1': '05db1fb1a3a478c0074c5486e03eae05a327e3fb9a945608609a7b76e2684972',
    'thyratron.ge_2d21_formal_v1': 'a95eea6666194dedceab27045c43ed579124897948e3290ea2a685d0717cef6a',
}
PRE_PREVIEW_RELEASE_EAEF_SELECTOR = (672166, 'eca5d6a765aebc026eab9511e7d71568eb97b3ab498cc915e57aeea0c9d35575')
PREVIEW_RELEASE_EAEF_TRANSITIONS = {
    'core/python/gxtxt_job_supervisor.py': ((159388, '44dac590c0038264f175fcbbfd485910c07472fbf866257d3894117b5a97d75e'), (161693, '9050fb579ede530f4f5f543aeeb9862f4f56af79974d612e798ca445a1c3a0c2')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((214508, 'd542cddffbf8952f03e0fa84890845108c1c18dc3ee4aef0e1faafd89e5a36b7'), (230791, '501ee742489799ebf8c192da68d85014dee20e19100fcc5b6de810b62c55e6f3')),
    'core/python/gxtxt_python_script_execution.py': ((9043, '6d69b557d0ce90d9aada8936cae4c0188d970d3d6a5415e1334ddcac3f7b628c'), (10022, '6c2574da66016382420ec3a1e6316d75eb002ad345a69f4127174a22fda61136')),
    'core/script_bindings/dataset_preview.py': ((2868, 'e7eaf6e7ec0f09c239c68e48d7f60a9d209102fa94cc7074a1c1e0d7ef950f76'), (3374, '1f65901bceaa775ea41e3656cf0538774d3dc2307271c17f0e47199eb3690c7e')),
    'core/tcl/dataset_preview_cache.tcl': ((69504, '52eabb3500b51b5c24b14663e294d2d01ad4997200309a3d9734714180a78529'), (71264, 'a748cdae7a1c4a133fb0a0f0875e81a6cac80364dff71acb6e22a1e718d2501c')),
    'core/tcl/dataset_publication_api_v2.script_bridge_policy.json': ((61129, 'ab31acda4381ed0f049904aa5a06814a4c25ce19cf8f4180b8b74656f4249a98'), (72105, 'f404bb38546046354123e8147bce1470bc31de411c4d11103b11aa73505c241d')),
    'core/tcl/dataset_publication_api_v2.tcl': ((86403, '83325fc84aebdae79d050eac8839b5c2c473bb21e98e5b994bff324ed507bca9'), (86688, '09d498fc81490f64c9c6f63feda9d5a61e8849db7dda75496193916904cf4534')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((25001, '67c150a08f0cd4302d94fe00c63158135b0e0a9afbf0835e675cd5ada5f1f53e'), (30098, 'c31de9d27a3723086ee0fdd4b3465bc9d1f856cb63a4576254dd00210a49aab5')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((633245, 'f3bef0b9d8bd4b3241a3770c23ec5f136b2781977376edae8ecb2be90f90ea5f'), (654417, '61b41dd2464b50781929a2a35ca5dc5c26cb7e69ce87b7b8c7cb7c3fb55b2d00')),
}
PRE_MODULE_INVENTORY_F481_CATALOG = '083c3f24952c951e3c1b34a796abe6d97e5960657879f4bc86000cf05d4071e8'
PRE_MODULE_INVENTORY_F481_MANIFESTS = {
    'function.accepted_polynomial_v1': '26f5438dc31d265ffdf9ec5ccd924572fc840c249850f83df849b3d5516ef5da',
    'function.finite_sum_v1': '0ca77de97c198363cb1f5c45095d1704cc7ec08dcd185929451a1b59135f06c9',
    'function.fourier_partial_sum_v1': '390c857bf80bf733675b0429daf2641240c9afa6d8c145035b0e2412fbc0d524',
    'function.functional_series_v1': '8a232b7db0bbd98227e904c65674fea864bcacea92daae83c0fe1efa6857eb0e',
    'function.koren_static_6bx7_v1': '6e99abf2d87709f2d82165796adfc3f80c8794f727bd4f426204af746ff71e91',
    'function.laplace_rectangular_pulse_v1': '924a5a8e1962f7853127a9abc6f9d1e17ff354e31c0acf3a22ffd8136ba94e0b',
    'function.physical_surface_v1': 'c9f6f70826d8bd581b41acfd58e58cceae284f978e5a5efc7574862628e104f4',
    'function.piecewise_real_v1': '208ec19e28b5204e178da2771e07315c30a144913ca4b2ff474dd4fc8fdb0b00',
    'function.quantity_pointwise_sum_v1': '0891df587945c768d72a666ced67e21320bd53b87ddee549b5f028f74a5e290f',
    'function.quantity_real_ast_v1': '832b4746251fb10702afa926a1e72e82ba9bfaaf0b38dc24e158cfe36106d490',
    'function.scalar_real_ast_v1': '81863446e20dfbbd9286336b228af398540ae3d076fe48da3c4a93d059c09e04',
    'function.variational_quadratic_v1': 'd7d02dfc3682b2c1b232be3d939b0c7e225b50de0f5e7e0871018b24424d72c2',
    'polynomial.scaled_binary64_v1': '6ba90cb3d04faec1f8e8681291376e017863d47efcfe0b4bf712cecb30faf2fd',
    'thyratron.ge_2d21_formal_v1': '59d1b8cf9a7041df3f25ff3d32b4019ae51db2cab4b40c8495ca8738ea1f12a2',
}
PRE_MODULE_INVENTORY_F481_SELECTOR = (677117, 'dae0552f81f20cfce23aa5de949a9e6c71118f6ecf71d41e68903a8ac5fce4c5')
MODULE_INVENTORY_F481_TRANSITIONS = {
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '1ac560f7bf57e5121a97b9ec544b82862a7aa6c7b0adb96bac091bb891d40693'), (14312, '911002f53f45a2b3656e58da7e4755ab8e74e0ff8f1c548712f2034f37396ef3')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '1ac560f7bf57e5121a97b9ec544b82862a7aa6c7b0adb96bac091bb891d40693'), (14312, '911002f53f45a2b3656e58da7e4755ab8e74e0ff8f1c548712f2034f37396ef3')),
}
PRE_SCALAR_AST_SUBTRACTION_CATALOG = '81206896c0176649aaa2646cbd5fcd47afea6b55da365704c1078dba880d4bf4'
PRE_SCALAR_AST_SUBTRACTION_MANIFESTS = {
    'function.accepted_polynomial_v1': '25cb05426c0b9dea10d3849f2b7870fbd0a26ae216362010127cd44d7c274582',
    'function.finite_sum_v1': 'cc7c8d66db52617421ac0c4999681970c944cd95182cb95158ff4c3f2d7b0cdc',
    'function.fourier_partial_sum_v1': 'eaeb2faf75f435265efaf8d67b049784b78101a72277c07449f38fef81380554',
    'function.functional_series_v1': '939f0730beaf513577efa0f6e284a2745c2a2a630e30a3f8b618bfb536656f95',
    'function.koren_static_6bx7_v1': '4b6b1a196c62ffc459e9aabf6e8d01ee5a7429cad38a299e64fdf035f837ad59',
    'function.laplace_rectangular_pulse_v1': '274ae0162b610d321088d4224d3d7a6d04ea5abd8dc319a7781c25d27eb19ffd',
    'function.physical_surface_v1': 'e88838e3a5bcd55b714a7c0da45426d2aadcbfc7fa09c58f17aaa302d4be8dbe',
    'function.piecewise_real_v1': 'f865dfff436375756d0dcaf665252b33481cec1f8395260ff1f6467d66720f06',
    'function.quantity_pointwise_sum_v1': '520e5cdf05be88f531e85f6c2118a8ab4f8c6f91f99e95a172fc5d5dce52f10d',
    'function.quantity_real_ast_v1': '69de0b5ee0115d181dccc39899e8ef0d5a5381e2143dce2cbada50103e4d25a6',
    'function.scalar_real_ast_v1': '03a2143e7c87ea289ae0b58c6cbadba44025fbe2cfb44f7e396c539a64bd88c8',
    'function.variational_quadratic_v1': '48283a15ee4e4966b17a64b017bb2a048b40aff794d812a99717d698ae8ce41f',
    'polynomial.scaled_binary64_v1': '1ee505f9f1063486ddb9d51c6d58da7960732a6eb2f52733d982206dde3658e8',
    'thyratron.ge_2d21_formal_v1': '03065594937d22695a3c1d842538aebabaab7ea9aa6f992a61dbd34a0c87fcd2',
}
PRE_SCALAR_AST_SUBTRACTION_SELECTOR = (680601, 'bba8f0f49a325cba7e27335dc66ec8dea38779bf96cfb6c2b691ea2ebd4d567e')
SCALAR_AST_SUBTRACTION_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((41947, 'fbf5f207f6241d44f01b19d9389da9e1c3f8956cd64f1b7383fef3a3838f36a8'), (42839, 'd7d59eab4ba570ffeac75c1a6d6500555ae610714f64ad8ae8b0441529a38a2f')),
    'core/tcl/dataset_publication_api_v2.script_bridge_policy.json': ((72105, 'f404bb38546046354123e8147bce1470bc31de411c4d11103b11aa73505c241d'), (83385, 'a0b5c2681bfb150ece4c75dfad1dcfa15d2ac4974a8757bd4f5f3e556088fd75')),
    'core/tcl/dataset_publication_api_v2.tcl': ((86688, '09d498fc81490f64c9c6f63feda9d5a61e8849db7dda75496193916904cf4534'), (86714, '01f1425a323a43c8edd8145deca92af52761feecc9f73de99d03de940d51375b')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((286501, '719337cf13f42ee2df8e1b44ef839f7cec65a2978c809569baebc90c0c7b76e2'), (290668, 'e4d47eaf4efa39695146f886272f25deb86b0a5c3d82bef8a2991b3c368c0c63')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((654417, '61b41dd2464b50781929a2a35ca5dc5c26cb7e69ce87b7b8c7cb7c3fb55b2d00'), (691497, '3a93d25f4f094683a32b32e76010dd2c73808205d4bbcc077cbba8ed25030a21')),
    'core/tcl/script_job_api_v1.tcl': ((116104, 'bdf4e23d57c2741026bb5dcba684e34779b4f567f7e3441b61629d501a191a33'), (116259, 'd23449a80b54392575c9c7e1d420c264d15a60dc4d04a81bb67dff8cd671c6a3')),
    'core/tcl/script_parameter_dataset_v1.script_bridge_policy.json': ((24176, 'e689b711c725010f7deb3c025dc724964d5dd79072de7268aba5f70790a108d9'), (26966, 'c2a166b425afd270873b34c9e0b4cf8f1338cc00276d604e0962910a783d7199')),
    'core/tcl/viewer_gui_laboratory_v1.script_bridge_policy.json': ((37163, '0441087c925cecdecf115da9309f64b34d1dc56b2164f91d50fd8ab1c907bb33'), (37931, '00c3bc6d8be14370c64b8c5cbab3284f1cbdfa46d22ba7a00d042c4ecd1b612b')),
}
PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG = '0e541f25c9679dff4f4b554e0e462e4f8b677319fc43136d0548b4191e30d81a'
PRE_WORKSPACE_WRITE_RECOVERY6386_MANIFESTS = {
    'function.accepted_polynomial_v1': '5ffd959cec28020d01abbce799fcf58f8bed4cf37fb2e260f65558f491a341f3',
    'function.finite_sum_v1': '2e32941c166ae6a030dcddc23c8477037ad517a8753ba17449ed7a85222750d9',
    'function.fourier_partial_sum_v1': '7e54362f7352558440cf96e074495e4a40c444797d08657b9323a12984c1887d',
    'function.functional_series_v1': '51f601047680bc56875f20cb67696187fe814a63b61b2875b9e69948f496456b',
    'function.koren_static_6bx7_v1': 'fbe6b495cb7b728ea8e0607c54cf26fb1e48d62c45e6b72cd0abf4a40448469f',
    'function.laplace_rectangular_pulse_v1': '78c215ed5586f538b99a739249c1225735a3a68dc1684cd01d61981c51a3957c',
    'function.physical_surface_v1': '557140a734b4c80e1793140ec6c7d8867f673df0a413d8ce2d19a2953a6e7b87',
    'function.piecewise_real_v1': '5531daaa3b5c1ad420e4c2175cfa7ae74a3ef2622ef738aa88f4997f47d3dba5',
    'function.quantity_pointwise_sum_v1': '602834a59f3e938f592844b397e2eff7d5fd9819c52268b54e86f0dadf697b56',
    'function.quantity_real_ast_v1': '6566b7ec95af14005d118a520636b8c5140e8ff12b474ebb68d58ba0fc60f89e',
    'function.scalar_real_ast_v1': '197c6934debd9035f86537d7fdc4ffb4e49c4240de0fc56b6f373e1ffb8f55ed',
    'function.variational_quadratic_v1': '1a2fe8efc8a8c886e1565558a4f0f9df4e646df6ffe780ba924c898f6e7a2609',
    'polynomial.scaled_binary64_v1': '7a47bfd7bb9b85e2bff4e9dd0860321417bb93f4599b19ff4f64e8472203da08',
    'thyratron.ge_2d21_formal_v1': '73df862d539c56e649298caea502ac575b8ba66f404c888b21e6527454e0723e',
}
PRE_WORKSPACE_WRITE_RECOVERY6386_SELECTOR = (686277, '4c6839ba6c4c89a7752050ccbabd8d1809e5093c535a48c1eff6aa5e35a77073')
WORKSPACE_WRITE_RECOVERY6386_TRANSITIONS = {
    'core/tcl/native_workspace_api_v1.script_bridge_policy.json': ((31858, 'bc0db64041dab9ad8dd346fbeb686ae31afcd50c32a71fa4b1997db12266301a'), (51248, '8d5fe2a28c9fe1644de4ff1f18834d2de565dc68285ca1efed975f06f37a1ed2')),
    'core/tcl/scientific_history_native.script_bridge_policy.json': ((33471, 'c63816c0adc2b46f1c22f4fedcae51b1b22aa25184c0368d0b937961a180b113'), (33968, '7967c8e2b6110cd1402949ac80421db0dca7bbca123681c54d9a6494e8b4a715')),
    'core/tcl/scientific_history_native.tcl': ((37025, '80a370df69bd8586fad182ef782432b0fe581037eb56bd95d9e2a613dd97e531'), (37327, '370cece4ecbc8a1f5614a93caec51ee2ac3421659d8d6b402aa345f72b02487d')),
    'core/workspace/libgxtxt_workspace.so': ((10463600, 'ab9ebc7478f9116bcf997efaa5222d5f83b090f66c044448e65f074521856e35'), (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')),
}
PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG = 'a48b1ea6b5876c28536e98fba8fa098d6e39cdec9670ef43d05add6906568027'
PRE_EXPRESSION_SOURCE_CUSTODY_MANIFESTS = {
    'function.accepted_polynomial_v1': 'cad5f785292ccd9cd45672526ab2771c95bfb2cd2cf6c84c897faa1f6a10d912',
    'function.finite_sum_v1': '1ccaed0e6a0b88d716a850e2a33ce6fe4c0eeff17d6d881534c79096489602c8',
    'function.fourier_partial_sum_v1': '7232a2573c0d3490767df9ee78c4ca2f9d5d58163c311eeb2488084bc4005f3d',
    'function.functional_series_v1': '67290dc7def307d64656a73738c6577ed66bfb4c5e37c537ea10f19290802914',
    'function.koren_static_6bx7_v1': '49e29ef83f503c652bef41362bd7e8d588b5feeea1b6a6d1a2fba51def877b55',
    'function.laplace_rectangular_pulse_v1': '8787bae91bf03cb00e317772018acb60c252ad7d39b00c1b5aaa9ee656560e6d',
    'function.physical_surface_v1': 'f7f84d770289bba9a61d394796e862ec252a7c05449ae3602169b767ed88c68a',
    'function.piecewise_real_v1': '312c8940724953d1edce8df646c2e8aa92560d5aa133ac4eec962a5b36d95e2e',
    'function.quantity_pointwise_sum_v1': 'd32cd7679eb2c1d00783d3e87deff195a6d2846c432d9903ef668abf0a7e48bc',
    'function.quantity_real_ast_v1': '69ff826155ad12c496ff0fb3c4146680fb1ae23e206e9b11b198cf71fb637a06',
    'function.scalar_real_ast_v1': '65494ab8cc42a3991220fa04900c30d10a3f3ed4655f0a18513c7d999b33fd43',
    'function.variational_quadratic_v1': 'aa16a8303c2a1e97c863b9d0a82cb09c407d5aad81103b2e04dcb0987f4213e1',
    'polynomial.scaled_binary64_v1': '6696aa274c794f18ad04ddb2e20ff6bc30d2fa434923ccfda462ac09671465b4',
    'thyratron.ge_2d21_formal_v1': '29253c60db5677057e6ef50a14e633e524b130a8ec516f3925593c7fdff4b2c2',
}
PRE_EXPRESSION_SOURCE_CUSTODY_SELECTOR = (690955, 'eb5f03f9b1980d39daa77209d32e115961941fef09cf2a51a5bb8181814d6ac0')
EXPRESSION_SOURCE_CUSTODY_TRANSITIONS = {
    'app/gui/dataset_browser.tcl': ((65987, '58b9a78257e1a4865827896bf0af1fb2e93cc5bf457fe08f3b172db459e6abc8'), (65998, '6047618cca2a61b8eeac18e3dfc91df3361a49bf9dbec1fb6d80369e7e3d36c4')),
    'core/octave/io/gxtxt_publication_v2_open.m': ((3379, '1937a1be4f7ccd813107fd12560e61c664c5fcce91abed3e6d3b3699c10d98a8'), (4229, '285dea3cc9dda4d23cc6383344cbeea0b85e1035a0d54952585d8703f8a52e3a')),
    'core/python/gxtxt_function_object_host_v1.py': ((42839, 'd7d59eab4ba570ffeac75c1a6d6500555ae610714f64ad8ae8b0441529a38a2f'), (43161, '214a4e09543eacc0238d0f5251028c98e8f5e7f1b881731209ce9f2b8935dd59')),
    'core/tcl/analysis_source_dataset_metadata_runtime_v1.tcl': ((4810, 'f0531140e2b82cd189816d3b87f3980d204b64cbb8932e7f50e3cc002bb520d2'), (5646, 'db93ce7aa5ed5bad2bb08e1cda3606e1f7abc413837d8bc2e6c77b0afe5415cc')),
    'core/tcl/dataset_publication_v2_bridge.tcl': ((11249, '0c7749f5418a5ff7587c271726c10c85988cd73ffbc65b81f8090134298ddc48'), (12363, 'acb11a49c4eed83984adf5d1e5bf5f5455f990a3bd52a1c816fd01e4bad11c2d')),
}
PRE_PREVIEW_SERIAL_F5DD_CATALOG = '00e27cf37a69131db23b8bcc0ff353b11196ccac6c57916163eb44bbaa9921b9'
PRE_PREVIEW_SERIAL_F5DD_MANIFESTS = {
    'function.accepted_polynomial_v1': 'cb211622e59224775aef9f59a7f3f0a99abace133f8aefa3f6d289c4976295fc',
    'function.finite_sum_v1': 'bfaf3aeb6b6663091d9477d90cbccb7c3a9a5ee351e2d64a49eb8ca54c6e78cb',
    'function.fourier_partial_sum_v1': 'ac25db17a6ffec6016f9cdb7d9544e3ad108e95ccb692e9c1277a52a38eb7e98',
    'function.functional_series_v1': 'c66c95f7c6540983a20586c72e59614b5d28315f6b2899240e0eea8adb8bdbdd',
    'function.koren_static_6bx7_v1': 'b4f4bdbd563771fbad972a7d28491988d0613ceeb48615887525cf15e571707c',
    'function.laplace_rectangular_pulse_v1': '8057c89db39e99006f8408681f42009ceccd7376b18ff4fc343fbf99d386e0f8',
    'function.physical_surface_v1': '8878000efc64288b1cac09788c5b49ca4353c3888e5b1aa4d1952de31b59b586',
    'function.piecewise_real_v1': 'f23eeb18fb47ee1301b8b8a6be420d9e4e4fefad8000bdc911a8927747502bf9',
    'function.quantity_pointwise_sum_v1': '5a5366b57d55ae455b68e6e1586634c40d22cb8325b01dd0582d24ed508fce59',
    'function.quantity_real_ast_v1': 'ea6f612f142b8d4505907a2f56611cbb92f85955b5ccb33702d86084f6b9d25c',
    'function.scalar_real_ast_v1': '1d5290a1e2b9547c4ea42685b4c394ceca999a8a2cd229943056b968a76a177d',
    'function.variational_quadratic_v1': 'e49f800d5591f4db2347df4c7a826efbd8c6b145974434c7915355e46c1c6932',
    'polynomial.scaled_binary64_v1': '6ae4172fa491f379d7a852585473d884c8aeecdd03f479d88db2281186273732',
    'thyratron.ge_2d21_formal_v1': 'e6cf6a1339008cd57001c3af6ee74d3e76385d10abd627eb643ebfd3a068fde7',
}
PRE_PREVIEW_SERIAL_F5DD_SELECTOR = (696251, '8ac4d90b5bf75fe6e9f105cb77f4223787b6d48809cb95db6b16398eec1db10b')
PREVIEW_SERIAL_F5DD_TRANSITIONS = {
    'core/tcl/dataset_preview_cache.tcl': ((71264, 'a748cdae7a1c4a133fb0a0f0875e81a6cac80364dff71acb6e22a1e718d2501c'), (80259, 'e13723dc68944342de74c0090a888d7b0df9848c64fe4f5086a8be90384206a5')),
}
PRE_SCALAR_GUARDED_OPERATIONS_CATALOG = '5660755d5d4edf5dfe82559d40517012ddbf73efd00989934f6b1d1781879121'
PRE_SCALAR_GUARDED_OPERATIONS_MANIFESTS = {
    'function.accepted_polynomial_v1': '2da465f0c2e27cee31c191859f0eaf710addb8b55ef9f79d2dbdf8ca481e1c39',
    'function.finite_sum_v1': 'c20353abbf53e7a32b51254249e91218a2fc743e01073ff0456ccedeb1a05897',
    'function.fourier_partial_sum_v1': '85fe39a0b719ea858ce0bba7d500c4f098bcec40d32729268aa5a2830303d13b',
    'function.functional_series_v1': '25ace5431bc6de069bba845e45746f548e916950f1b6504619ac2824d370d402',
    'function.koren_static_6bx7_v1': '9f6bea7d76179196269f34280522bf5fe620547cd982efd364a77b58787ddee3',
    'function.laplace_rectangular_pulse_v1': '4492f926b4d985d8e41a553d92261c8c2b7223673f641020acbb3fee9e06386d',
    'function.physical_surface_v1': '56c623b1a41caa5f5ade14a2af86f5479396f7f91f45860285c294f80ed23e58',
    'function.piecewise_real_v1': '7b510c77561fa7de5c11749be0d06c083dfec64c5d7291c7b262179a5decc98d',
    'function.quantity_pointwise_sum_v1': '4871982654d28dd1e4f210c8869dee197a8ca1cd958b9145f1ca8d3f25b3f4e0',
    'function.quantity_real_ast_v1': 'f14d135d3922a220ba7be47d7de7d37eaf6714a4b287ae136e750f5532143b5d',
    'function.scalar_real_ast_v1': '17543a468b9c59bd079dce2c07f9814958f1ab823caffd040239ece2e32452ae',
    'function.variational_quadratic_v1': '5886e2ce7f53658d11a302eb46756898fe44165b44a6c0f2191024a2786286e8',
    'polynomial.scaled_binary64_v1': '607025eff1335dcec12d9ed2bc73c95ea401f7096fbdb0567620dd3192850340',
    'thyratron.ge_2d21_formal_v1': '1a47de99497b159aa8c8dc898a47709164556573f28fb60795af676890b9a0dc',
}
PRE_SCALAR_GUARDED_OPERATIONS_SELECTOR = (699693, '7710b9bbddc5cb03c4546fe330c47246f503b14c288b63db4bf398d163fc1b82')
SCALAR_GUARDED_OPERATIONS_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((43161, '214a4e09543eacc0238d0f5251028c98e8f5e7f1b881731209ce9f2b8935dd59'), (43770, 'c1124502b9ccd555fd733742523d5fa0b16cca3736116c71de7e0f9bd2ed998a')),
}
PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG = 'dc91a50b521334a8b6ec05e30c2e14b403fb3b36197fea616059492eca0ba533'
PRE_NATIVE3D_TRUSTED_OS_MEMORY_MANIFESTS = {
    'function.accepted_polynomial_v1': 'ff5f85b1b779fc39be528640c71ed83c6729f22d58ea2b3a6b9afc9f127863ef',
    'function.finite_sum_v1': 'c640730a0650dddd1be713b40ec7862a256bf295642ace83e1fb6715eca4ef33',
    'function.fourier_partial_sum_v1': '91e7d9a77e48ad3ba4553ff260e259325bcc7287d8934be6db26fbc31efceac5',
    'function.functional_series_v1': 'a436c125a3a987976b9023dd471a55af4263804cfaa91d9ce71ac1e9990a3f9a',
    'function.koren_static_6bx7_v1': '47d6c3830a79aebf9bdb31515c3451b7094ff934362b276b2f2f9e7e7a4d076c',
    'function.laplace_rectangular_pulse_v1': '274ab0672004e674f62a10a23e20b125f3d9bd7c47ec12c08793f8e16e06e949',
    'function.physical_surface_v1': 'bd0ffbf44dc8dcb741e5880dc4e3b4f5ba33a63531ddbe4cda2523e8aa7730b1',
    'function.piecewise_real_v1': 'bba875b70d943f460a3bc18ea49aaf5821fc1762f5e59804d914d6d47d38dbc2',
    'function.quantity_pointwise_sum_v1': 'aede6c67e8895c0d0ede734bb87cbec8fbe2a8fde86db558e91d61545ef1e0c4',
    'function.quantity_real_ast_v1': '6c4c06daeb53acc29e940ad628be956b72c8bc56a25d74651652e0ec0b0a253c',
    'function.scalar_real_ast_v1': '9ccdbecafa50a74f13e9e8e53c9c0d320f6b10493acc67b41ad5d8857ed055a5',
    'function.variational_quadratic_v1': '098a0f25a1f75cfe4b66472c192e7f9871b9beb86ecd6472c90445170cc5d40a',
    'polynomial.scaled_binary64_v1': '3549a6bedb88966f66ca80336ec5abeffa89a24d7efe560cabe8023607f95af3',
    'thyratron.ge_2d21_formal_v1': '12300aca8d8117d1fd3f9bb4ed63abba6d3689d2b20717c452366c681233fc07',
}
PRE_NATIVE3D_TRUSTED_OS_MEMORY_SELECTOR = (704331, '61fdb84f7fd88b9d84f354d874aaa059f4ded92693c71a8d5a4c3a5c1a48af77')
NATIVE3D_TRUSTED_OS_MEMORY_TRANSITIONS = {
    'app/gui/configuration_page.tcl': ((40568, '8bcb1a407d69e98e172c60c45d011a603d256327e83d73deff6298455f6d6f45'), (40883, 'e092c976ce79531cee04b03aea9418b7bc6ddfa19a36a91429a6f0375938f7f5')),
    'core/python/gxtxt_function_object_host_v1.py': ((43770, 'c1124502b9ccd555fd733742523d5fa0b16cca3736116c71de7e0f9bd2ed998a'), (44094, '767bba0758d8d7bf4b4bd7be19eb880aff26bc0dada46a51fa006994131f509c')),
    'core/tcl/configuration_api_v1.script_bridge_policy.json': ((15538, '166fe130f12c8a6f6a22e5837856afccf16ffaa163bdf624c1aa81d66f50691d'), (20254, '6a8d8d111741aedb281019c22c9ea53ca9c770c8bbe963f0db2d2f470ac07faf')),
    'core/tcl/configuration_api_v1.tcl': ((35125, '90ec8e51a6fb1d8023171499a1b9a9f022e26922b4ec15a3e99837ea61c9d89b'), (35120, 'e42a938bfcc2882f6f2efb8cb2433b03ed73e72c9a7d9a77f5e5993d3ee34b0f')),
    'core/tcl/mesh_dataset_viewer_v1.tcl': ((26237, '110a78369cc871f01de2a974757718ef60f4c49e8477c5f06663674716c71a81'), (26120, 'edcf03dd37aa504803ce32ba83482a241d50aa7acc6d5aad0a40fbe76b3abc14')),
    'core/tcl/module_api_v1.script_bridge_policy.json': ((7217, 'f3757fb40db378444c01f4d6b58a2a207bb415be2bdd88f0de29ee2513f83a22'), (9914, 'ea327d44c0c7025f3ed05cc0cf960a85a91a61c22e79bb177851c5c62cac22ba')),
    'core/tcl/native3d_cad_surface_v1.script_bridge_policy.json': ((15290, 'd7fa2ea1372635fccde907a333e94424cc7d6cc288d684115c82c6e3b875d87d'), (16587, 'eb0e91cdda04ec1c97e40e01cc0815162fc0b198a11e709fd9e19bd0c67a9a5e')),
    'core/tcl/native3d_compact_preview_v1.script_bridge_policy.json': ((7773, '0499f1bb9d7c626286c47202468ebe8a943e3cf4d94515c0be34b34d8f8303d1'), (10318, '771a087ba9575004c75850c905c85a6a1cbc9025ecbf487b9d41511919c39731')),
    'core/tcl/native3d_compact_preview_v1.tcl': ((36515, 'c8f16d8d92ed7062b5e54cba93868b0df4a37621a033212052da6109b3f93f22'), (36399, 'a6542e97ad4954f1d600dc9f5368898bd7a2a0d95583d553421324fa535ca450')),
    'core/tcl/native3d_gui_host_v1.script_bridge_policy.json': ((38840, 'd2f9cfe12ce8e30652b86f1fb1fd7a89033bb1dd4b62e485d8967079f4c23557'), (52475, 'e00ec0c1e8479726a25941defb0faf59092b54274b500be2870ea78b73203112')),
    'core/tcl/native3d_gui_host_v1.tcl': ((179732, '07299d792255795f2aecc2a48086e71c907a66e279c6ef85fae8fb489d13ad53'), (178530, 'cd0d7cbd7e2569ee0edf3d798a4851b9c71707886668741bf75b77ef252edb8d')),
    'core/tcl/native3d_gui_host_v2.script_bridge_policy.json': ((34885, '2aec77c71d17fd0bc6bb8d4dfc6243de9478f5f44aab4e928da28578f7d231aa'), (44581, 'd515bb3c9345552c5c6d75db2105f86f39adfc872df9840229e23d004e3c325d')),
    'core/tcl/native3d_gui_host_v2.tcl': ((46963, '1c9109ebc0b4713ceddfc75df5df3fa6750e818c51c6b4c0e4931dd2d0e130c3'), (46517, '32e7ccb127bd02e8b16b1bf7cd84a5eb20e18082102ace40a3e32545e3e02dcd')),
    'core/tcl/scientific_multiview_host_api_v1.script_bridge_policy.json': ((11062, 'c095b3f9434d8bb6e666619ab7e522ae7688aa6bd8484658ef34d500a01f1f78'), (14780, '05eb5f84c48de0a23e20ce4831de3c935908e588fa2326a57dd245aa8bde5a56')),
    'core/tcl/scientific_multiview_host_api_v1.tcl': ((33053, '98bc527671bebde9e9ce34c3595fd7ab83db432315a58d27162bb78d2f5c1cb7'), (32951, 'aa57b93239fc33e47d5ffe1917df7f2711db84de9d846d8858870f670043f540')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12227, '04ddefc13fa12a80dce0180dc171509c92237aa39da29b95af228ef9849a107f'), (12227, '2eee9769faaa6e26d2607d823ceeb10ee1daa6cfeb234b9cbec45ca68596c43e')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12227, '04ddefc13fa12a80dce0180dc171509c92237aa39da29b95af228ef9849a107f'), (12227, '2eee9769faaa6e26d2607d823ceeb10ee1daa6cfeb234b9cbec45ca68596c43e')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_model_tk.tcl': ((67003, 'd37c1c9f05037266fe92d2cf87a0d6138d06943faf7c78ea9216a32deb8a7f67'), (67747, '03f76a3bf0451413f68d1b4810798e445749e2eede0d34d3356fc967157604bd')),
}
PRE_MATH_DOC_ALIAS169_CATALOG = '887733ce0c430d6b0b6b31b6e2b0b83540ceab7c0db324e62395cd24b8e46711'
PRE_MATH_DOC_ALIAS169_MANIFESTS = {
    'function.scalar_real_ast_v1': '85cff1bdb414d63026da1bf4e11911fc1dd86767e05c14834d55fe0c2f92def5',
}
PRE_MATH_DOC_ALIAS169_SELECTOR = (712563, '8706e74806fec77285e608606929b9593ab9499309cae3ecac5df35796d28df2')
MATH_DOC_ALIAS169_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12227, '2eee9769faaa6e26d2607d823ceeb10ee1daa6cfeb234b9cbec45ca68596c43e'), (12227, 'cca974c7d7689b8339f21ad51cc5f81651ac9ca35b322811003041d9e88af612')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12227, '2eee9769faaa6e26d2607d823ceeb10ee1daa6cfeb234b9cbec45ca68596c43e'), (12227, 'cca974c7d7689b8339f21ad51cc5f81651ac9ca35b322811003041d9e88af612')),
}
PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG = '18d584953621019115917318bee97650dc23f16dcf58d29601bf7b46231c4c15'
PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_MANIFESTS = {
    'function.accepted_polynomial_v1': 'bf030145343baf1f72090e447dc4196326573928ea44aad31df73ae09ed103af',
    'function.finite_sum_v1': 'b6e9dbf59fed6500dd224a42cba506c7ac6f6884bc7735869f842ef4af976e21',
    'function.fourier_partial_sum_v1': 'a49123ff5e12dca3a5743e294933398d3b58a9c6062ee6e2a238a39aed0c28f6',
    'function.functional_series_v1': 'd188b75af1bc6b5a778e19c359fa7ede9fb4045c742bfb3fefba96225af6198f',
    'function.koren_static_6bx7_v1': '43dbafb6dbc3d04de6f9c0ae825b9179ad028d70dd59011cfc032ef7ba6f224d',
    'function.laplace_rectangular_pulse_v1': '58f4196d7780b4a53bd522b970d309380e18f08f54899fc215a97316608b228f',
    'function.physical_surface_v1': 'cf8f141713383f006827c4858ed62515cba8519052c23a1692a09fe3a2339602',
    'function.piecewise_real_v1': '6ba6caec213a50271d8f88367f00ad5f0c16a6b22efaaab01731ddee51a7889f',
    'function.quantity_pointwise_sum_v1': '9f69ba7c38bf47d1afb1d3fa15df7d1dc1157dcc8419c45283bc05e9206115e8',
    'function.quantity_real_ast_v1': '7114eafe704b275e66c8cf57ad4cd1639e729f3cec40a6b0480a90fbc785bf10',
    'function.scalar_real_ast_v1': '4bcea1645a66686cd2b4fc61d3b88d5af052f9ef6ed5c045564cdb56d65faf86',
    'function.variational_quadratic_v1': '711555459cd143ee6850202a01e5e630203cb9056a2388759dc9ba5b0a48b067',
    'polynomial.scaled_binary64_v1': '98fad0473961fe0820740f59668d5febd1995bee845f4bb2d6b5fa5161fd6121',
    'thyratron.ge_2d21_formal_v1': '1f31c5dffde093b6a12bb7c8ba0372c3cf0509f8d790c28662f1f67271707adc',
}
PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_SELECTOR = (713797, '10052a90aa1db8ca4929475914cd466fec61d0208b17c712256a1a464c53313f')
ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_TRANSITIONS = {
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((230791, '501ee742489799ebf8c192da68d85014dee20e19100fcc5b6de810b62c55e6f3'), (231578, 'db8f80e4feeda316484e9708b6da196466a93d12653215bf2238fbd613950401')),
    'core/python/gxtxt_script_inspection.py': ((50996, '0992740a38f14b3a9dcd27df401c9e59cda09409208188495db3e287235bc4cf'), (51340, '135e6974fad4ea4fb298112d6fdb660a09e624cd369a0a85d8cb2f9a93294d32')),
    'core/python/gxtxt_script_inspection.script_bridge_policy.json': ((10746, '410e4cc5cb8b31784b30f2dcfd00fcab6f60f284f8ef5f863cf38f27a71f0353'), (12799, '6c5817fe34f637ec81f96e166bf7aa515568548021ca90185c47af82e14624b5')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((45962, '0296b0f0ff3f9d4710b8dc52a1c6e20ba0efae3cc633bff1df3fe899ef24c424'), (47080, '7e5bdb4a3fe8f1e332c2176c43eadd2cabeb8cd881113be088c27221fbd9c0f7')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((50539, '8adad4cebed91b567cf2061d6ceac9f70d8abdda8b4b36a5e67d0dd0009e0e25'), (50536, '13a7d0ad43c2a4e673ed7cb1cc17d4e09af6cdbdfec951ef4092b4050a7aa55b')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((691497, '3a93d25f4f094683a32b32e76010dd2c73808205d4bbcc077cbba8ed25030a21'), (692944, '6d3cbb739f1eae2b2d9cdf56d8326d67f733ed200c7ae3e8965e6b10c9592f39')),
    'core/tcl/session_workspace_gui_host.tcl': ((38283, '7dd328df38bdec9182a6bacf1d42d2fe43bc71df7c62d3c06a38cf3be665d219'), (38371, 'eafbcc43af7046a5eb08e3dcc31ac8cd799a7acec0accf1714ca273050d499f1')),
}
PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG = '64a646127ff8c47c376c500c6ed1b399712e8701d5ff86cc0b68397d0ce7231f'
PRE_MATH_GRAPH_PICK_VIEWPORT_MANIFESTS = {
    'function.accepted_polynomial_v1': '7c96595ed653ea77f8c2a8bcbffe9294be72424af37a16e11654a96a498252aa',
    'function.finite_sum_v1': '06b4d3b9cd609c040e8319122fc980d4bda696676cb2858192b7fd329a412446',
    'function.fourier_partial_sum_v1': '60ebe15cd8166b90d28ec15a8f35d7ad3253071b65633f54c159b754c8aaaac9',
    'function.functional_series_v1': '8792a98107f703ff2ca31b7df42dfc56048e6857c8a1324ece2f0f46ebfcc7db',
    'function.koren_static_6bx7_v1': '880a3dd860f16dc8980ea589671b185835888ec226da8545fd67b4d0b4db2f5a',
    'function.laplace_rectangular_pulse_v1': '453e2e4064545883d11f024e1efb87ae9c5fb942a1ec139e9e9b4b57847dad50',
    'function.physical_surface_v1': 'a3b8e550275a17d60531d4da2e13f3a244bf4b39ef94ae8624ca4e497d07c6b6',
    'function.piecewise_real_v1': 'fa974b0e0131c84cb6331061217beeeaca07a44e21ef3a033fa4596f6f6d4ab5',
    'function.quantity_pointwise_sum_v1': 'cce4c2d9f945476249ccf9bb1290821603aeb251d86dd71a5dab2293c412e2f3',
    'function.quantity_real_ast_v1': '78a22a307ac68123bd7e871293d43d9bf824cad314c7cc2447b6940fcf7fd118',
    'function.scalar_real_ast_v1': 'dfdd218ef2ca6297f82935f36d7bf7f75ab6e2179c815a8ee3b03a38dec0d1fb',
    'function.variational_quadratic_v1': '622d0a18a75411d04d347de93c3c5c0157998c24b4074b4771f65c813e660a5e',
    'polynomial.scaled_binary64_v1': '637d9a33612d55ee702ce50cf88c0e45fdaa8aeecf5933879493dfb439efda89',
    'thyratron.ge_2d21_formal_v1': '08ecb8141f2997063a6357f0c1940265a2b4a27651f904657be98ea455e00f13',
}
PRE_MATH_GRAPH_PICK_VIEWPORT_SELECTOR = (718839, 'c25582f5f2b7b9035c9d5b3babfd17f87eefd9562aa195c50941ec8f92056215')
MATH_GRAPH_PICK_VIEWPORT_TRANSITIONS = {
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((47080, '7e5bdb4a3fe8f1e332c2176c43eadd2cabeb8cd881113be088c27221fbd9c0f7'), (48228, '054b212de3c09480ff62078c9722d75ca7d3f5757cf0bf860191a2c6ddde3623')),
    'core/tcl/session_workspace_gui_host.tcl': ((38371, 'eafbcc43af7046a5eb08e3dcc31ac8cd799a7acec0accf1714ca273050d499f1'), (39599, '8803fc280443cfc971712aa17c84f88ef4b7017c36556b084838799098902f60')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12227, 'cca974c7d7689b8339f21ad51cc5f81651ac9ca35b322811003041d9e88af612'), (12227, '0ff0a9fcb1a69bd067ffa742f4f434186451f59b6fdee17b94b41258def291c1')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12227, 'cca974c7d7689b8339f21ad51cc5f81651ac9ca35b322811003041d9e88af612'), (12227, '0ff0a9fcb1a69bd067ffa742f4f434186451f59b6fdee17b94b41258def291c1')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_model_tk.tcl': ((67747, '03f76a3bf0451413f68d1b4810798e445749e2eede0d34d3356fc967157604bd'), (68176, 'fcc6b7867bfcc6be93b1bfdb5d1f4696017a633981ba37e8b3926a509d02fdc5')),
}
PRE_FINITE_TERM_SELECTION_CATALOG = 'e3860b899ebf3a4d1af4eb53c06129f3dae2406f57741041c054d554d76ecaa4'
PRE_FINITE_TERM_SELECTION_MANIFESTS = {
    'function.accepted_polynomial_v1': 'bb96d631d85f0946f3481d18ac71e069b5f6e140ec043da178e000c71afd8be3',
    'function.finite_sum_v1': '0aeb51c5e062fb272346de83eb000e9720255a3bb6e058e28a9639063ecdd276',
    'function.fourier_partial_sum_v1': '61ab91ebb81d3338546f49f297429972f9f3912f81e36322507f9357bfe8055c',
    'function.functional_series_v1': '190656e4615c6551b08fc673acb3202c6632f9592b8b1474421956f518c28c33',
    'function.koren_static_6bx7_v1': '7bdfe1e99f0c11137f94237025e28851ad6a47a3adde8f474cb01bf46a94b507',
    'function.laplace_rectangular_pulse_v1': '53a76a37e63260176776bc73a9c19a81cdfb0e9bedcb99353bca2d519ca65f14',
    'function.physical_surface_v1': '9fe7b3e12fa0d4c1cf141095dc7b230df41e87d4fafc669eeb4507f4babb8d29',
    'function.piecewise_real_v1': 'd3bfcc0217f093ede670f19ce0cd3030b8e995cdb4254410ce826e21796e9e7e',
    'function.quantity_pointwise_sum_v1': '8bff9d8ed4d4c3045b857a845e65f235a5ce081fad40e5ba5d6540e6cf04f0d5',
    'function.quantity_real_ast_v1': '8e69c1d4c33250253641eec50c489d6ecedba68b918b85d9189f1e827ee7130c',
    'function.scalar_real_ast_v1': 'e54eb02f9f7a351f54df336e2a97bfe4831bd9a7d362bb5a0b5eca4447155459',
    'function.variational_quadratic_v1': '4d3df848ae8343c8a16ad0b8024c98075e883c52f52c2000f916b72700f8529b',
    'polynomial.scaled_binary64_v1': '31ead113cf6ab105d6071786392bc453064b9d328669ac6f5f73a2f965a1ecfa',
    'thyratron.ge_2d21_formal_v1': 'c7bbde251b826334ecb51d96f96969aedd85a68f1e69831babb94bb5f4e5752f',
}
PRE_FINITE_TERM_SELECTION_SELECTOR = (723314, '26ba0109509b34ebf0e42ead5e3241fb25e302e337f3c74f162bcfa485bcc5f9')
FINITE_TERM_SELECTION_TRANSITIONS = {
    'core/mathematics/function_logical_inspection_v1.py': ((10924, '96d9983e352fb49f220878525c92e1545f0ff92092c94983ddbb6709af9f56b0'), (10978, 'f766de91e0d7afabee8ca89aac8fa1d7ce8f228a7334bccdb846d69a45256fbf')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((17623, '06883a74fbf92b7a2277e4cc0b23242411189a1536a8c534b6cddf45383b9014'), (17320, '4c91b10434947be2143ddf6d78434dc02bc7015869ca8baab7762f854c33e7b0')),
    'core/python/gxtxt_finite_function_evaluation_v1.py': ((26149, '69bd8c34b9760ebd1ad11fb58864bef57a18e401f2cfc43c9e91e2d246f07d6f'), (26252, '26d71c5d50e7196a99d93af8d0ee112e5c3ae1f5e724fe2ffdb524917f0cc955')),
    'core/python/gxtxt_function_execution_v1.py': ((38896, '376c553e248b68a954def5b74a9de70f33beceabcd33e4f7d3f85f8ebfcf48cd'), (40271, 'f9f929fced24175c36bbe4771fa2a7f095df206accef787d1ef23a9f271ca3e5')),
    'core/python/gxtxt_function_object_host_v1.py': ((44094, '767bba0758d8d7bf4b4bd7be19eb880aff26bc0dada46a51fa006994131f509c'), (49106, '8f5aca0f360c93d7f29655a322e209fcb9c2c12bad355b92fa5251fed4e7bec9')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((23878, '30666a9833ec0e0e0951052a61982368a5c0791ca260e83574ed6e5c6047afd5'), (23934, 'f94134533396593a1ff45bf3ab1f43a92c2f135a45fffc300d93fa58b1c32b5f')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((231578, 'db8f80e4feeda316484e9708b6da196466a93d12653215bf2238fbd613950401'), (231578, 'e120816f77e0ee4abd7267854f193d35848a78ff893547b6ca1d5cc57d2d3c43')),
    'core/python/gxtxt_script_inspection.py': ((51340, '135e6974fad4ea4fb298112d6fdb660a09e624cd369a0a85d8cb2f9a93294d32'), (55204, '19a869ccb46bb5a45f09d1063154013dcc07fcdc523f422193111aebf99667de')),
    'core/python/gxtxt_script_inspection.script_bridge_policy.json': ((12799, '6c5817fe34f637ec81f96e166bf7aa515568548021ca90185c47af82e14624b5'), (12799, '3068e634f1b8159134363344299ac59edc61bcab1ce892330e7b47015ef7ab2c')),
    'core/script_bindings/mathematical_model_provider.py': ((31195, '25552aecec35cf7dca9fb07134d997c0139cca3be5f5a5f81a745726e8be7df1'), (33380, 'a3bcf3d407b3cbec5badf7e9e3893f5406ee0c2e2a29ab877eb70f4666bc1b63')),
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': ((26307, '486946056bfdf5aff2cf31028be8b83ad98f86ee6baec27f19018768c9d0ac18'), (26745, 'ca7b5a24f12420c3a9a5d28f518e98edafe3ee7249ce4b8867f866463136d311')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((243103, '42c6400e28eeab396da2a06eabf999f223dfa21296758fe95a2ae1239f13ffeb'), (243103, '886374d092bb5f5e1fea19033d5b52fac7c913960d32b3d7c9608425933ef0c6')),
    'core/tcl/mathematical_function_object_v1.tcl': ((31255, 'a7c108a4cde405531d28c61c67dea9bf3d944c3b47efd13631445ff133d1c108'), (31317, 'e6102cf72036db4a4275b69a6107285594d40dfef19b5fc731e1ab08a78badd2')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((692944, '6d3cbb739f1eae2b2d9cdf56d8326d67f733ed200c7ae3e8965e6b10c9592f39'), (692944, '5b3be03e3c493893702805b5cfec415c619609e16982fa4daee79415d899799f')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '911002f53f45a2b3656e58da7e4755ab8e74e0ff8f1c548712f2034f37396ef3'), (14312, 'f772c54e8fbdecbc0f5dba9c0db1df7fc307ccac7faf7473855cfbc3c7d59deb')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '911002f53f45a2b3656e58da7e4755ab8e74e0ff8f1c548712f2034f37396ef3'), (14312, 'f772c54e8fbdecbc0f5dba9c0db1df7fc307ccac7faf7473855cfbc3c7d59deb')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_dense_polynomial_v1.m': ((10544, '90f647ffb67d6a4d093d0c99bd808b5b260733448383f95957b8b3488862f414'), (11726, 'dd9146e68914a9b020e74d5d0f9611ea5fa901d37af49afc40e0673932edfadc')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_finite_polynomial_v1.m': ((8458, '75eedc261ed6779d8c9a971cdd79f4b5a448d15a5cf304b14fa99283115e9179'), (9640, '17aa316cbbbe858c8735e6531a5ab90de03b7031e63c3968f2970ecd1949dd3f')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_geometric_prefix_v1.m': ((5431, 'ebee392cc09ca6c18a4fdecd99135aafaf9951a7902a14409f1e56662f165063'), (6238, '8c2b680acb8c269871211c73ea880632ced565e71b21fb39b466c7fc36dd1359')),
    'plugins/modules/math.numeric/api/octave/gxtxt_numeric_v1.m': ((158740, 'dba9ce38937e36c116f19f8519bcad7b8abc5cfaa2d1070f13856ac158b638d5'), (159288, '82ff73ac31f09151f52ee356a1ab74dab6566dec9e85383eeff706a561827736')),
    'plugins/modules/math.numeric/api/operations_v1.tsv': ((61760, 'e6423415ed46a8f99c655be01edc6cf928ab04bbd76a6cf9d8783669653b16aa'), (62471, 'b3ae1e5919955c0c11b8839b293672573d611a9827ca4cda0b29ebf9936faeae')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12227, '0ff0a9fcb1a69bd067ffa742f4f434186451f59b6fdee17b94b41258def291c1'), (12431, 'b1cfb610e33c1bdc12029d75f7913ac41ac7aba2246043aa3f8aa75f40d2649b')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12227, '0ff0a9fcb1a69bd067ffa742f4f434186451f59b6fdee17b94b41258def291c1'), (12431, 'b1cfb610e33c1bdc12029d75f7913ac41ac7aba2246043aa3f8aa75f40d2649b')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((57951, '7471c3133ae6168dd212ef5be48701cb284c40b5253c94a4388feedfcccfb0e6'), (59940, '110afb77961c86528093e94dc9953718dbf3f681b5dbf799dd832d46b6c7839f')),
}
PRE_ALGEBRA_OPERAND_HISTORY_CATALOG = 'c0c71bc0a4252166e1e7db722c0f766066203d77a0c7e2b563319be431322af2'
PRE_ALGEBRA_OPERAND_HISTORY_MANIFESTS = {
    'function.accepted_polynomial_v1': 'eb6fca0ae67a503c5b0c1ed2719670a6b17541442ec8c9171a84eefe4f8164f6',
    'function.finite_sum_v1': '69dbd1a5968c8be3d66025387db5f857fe2ed57e41fbaa4d86970633678694ee',
    'function.fourier_partial_sum_v1': '32184d84e3623a06a3a86b856942035713698a4b78ced688001e27f379f5f1f3',
    'function.functional_series_v1': 'fbdf4c7b0613b2b447ae908f2c9af830abca67e9cd6a07505f4cc34a849b246f',
    'function.koren_static_6bx7_v1': '0cc37a471752ae68adce259ac59eafc5db5676ae3d56c7014091c5c20cb7f800',
    'function.laplace_rectangular_pulse_v1': '07dac312b11cce4ea78e4f4d050a3b13298591a8d4f34ad12f33f8acea21991c',
    'function.physical_surface_v1': 'c929f68ec5b89cda6aefa698ab53d9a2ee68896dcd8c786ed62a284e3421c471',
    'function.piecewise_real_v1': '991d2c6eae9a9d57cd2e79634f750b302df1f8da4453b70fa33dc1541023903f',
    'function.quantity_pointwise_sum_v1': '16c876c690c5ac5857e9666e289affcd8bd0b968bfdd26b0d13f5889fcb23f6f',
    'function.quantity_real_ast_v1': '1d5b3de14931329add4447c36e5f4d6fcd22ab77d7b18852385519909a64e014',
    'function.scalar_real_ast_v1': '694da5d594f84ff0832af4980c028a5d864e0301edf49c3ccacde1213abb9af3',
    'function.variational_quadratic_v1': '2ac17c2f3307dfc8069c91239ed622691e8cf049a4df24cd1e7c23d361aeea21',
    'polynomial.scaled_binary64_v1': '96a1fb4260438d07dc09b6bb970168448d03066e839377d5cb59488911081e88',
    'thyratron.ge_2d21_formal_v1': 'bd9da1a8377c75e1e263da59e489c5b2df304c01be2698c89db73af57d5c9f4a',
}
PRE_ALGEBRA_OPERAND_HISTORY_SELECTOR = (734531, 'ad0f6754d4bcd781345756f9a09949f554a3e1bf5f822f1144b6ef1110e7bc06')
ALGEBRA_OPERAND_HISTORY_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12431, 'b1cfb610e33c1bdc12029d75f7913ac41ac7aba2246043aa3f8aa75f40d2649b'), (12431, 'b86efdc3ef9daeddd0a8f47985919d7c1e59923f1df9dd18476f4ba59d977314')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12431, 'b1cfb610e33c1bdc12029d75f7913ac41ac7aba2246043aa3f8aa75f40d2649b'), (12431, 'b86efdc3ef9daeddd0a8f47985919d7c1e59923f1df9dd18476f4ba59d977314')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.script_bridge_policy.json': ((91433, '281180b4462a2a24cc1fa855f60e9088681cfb1c2e2aaba3ef49ddbdbcd23caa'), (110335, 'c816221f984f7a89ec3cda8f0685122d29698b6f21bb38a26c7e8133046d4315')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.tcl': ((13700, '7c2b54b5a6bbf94c2590dd1041b83738ed40693caca9cf69d0bb059efdf52dd5'), (14825, '6727a8aa7d76f2bd87f441ea74fa7707ccb09a8a95fbed2c96666c740890285b')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_notebook_tk.tcl': ((19992, 'acfbedfab3108a243e0f5a4bc058023a622921eccd4bb2e66449f47af7e883ef'), (20336, 'c6dd5f1ce912f78401faf6a5f07d0d428bfceeafe43f055cf041d4ec2b0c4ff0')),
}
PRE_CUMULATIVE_M17_M22_CATALOG = '7aea0eb75608e45e2c38f48ff63542fb5faa17ed1f2c31a86d2ac126fb0653fc'
PRE_CUMULATIVE_M17_M22_MANIFESTS = {
    'function.accepted_polynomial_v1': '1ce7c85d4ca29218fd2cd76653b664b1510012b706854fbf7a0aee3bbd3440b9',
    'function.finite_sum_v1': '09c920ade7676571b80a41d0fbf8c125315263e94e97178d6bba2457b20262f8',
    'function.fourier_partial_sum_v1': '8291119a35c543074111257e70b9053e581b591fd7c4a5d81ab8a40d46fafe0b',
    'function.functional_series_v1': '7be412260172f1a3f204541a794d49388dfa3576d76542af62e75f2d266a833a',
    'function.koren_static_6bx7_v1': 'ffa1eed061496768be68f601cb8e4a4b8f45347fe03aab10faf5a9352e5757eb',
    'function.laplace_rectangular_pulse_v1': '9df608ba35d259ecb1177d922586b52ffc272426d15bc7e7fafbcb7d2b38c10a',
    'function.physical_surface_v1': 'c118316e1d0b0b29bfce8198eb22fdd43ff7a62817bf03a6d90cc67382ab4d6c',
    'function.piecewise_real_v1': 'e6cccbe84440df4e7ecfc8fe4923dd1f8e126a5ba8ded3a20f2df61f16f21a7e',
    'function.quantity_pointwise_sum_v1': 'cc6fa9118c191f6e3f7b58fdb84a07164e99fc3a8ae89188e776bd8ac1d06e60',
    'function.quantity_real_ast_v1': '298d02a17f78df6e4041baac28bbc7b3f00b8d6cea5af998c22f9ebef598d4a6',
    'function.scalar_real_ast_v1': '503a5ea816b41ae138bc5dc0a4e5c86bf4616661911fc6c92243c06faba02eb8',
    'function.variational_quadratic_v1': '98e10fe1eebb229e0339513bc0e1a538768e1448a78fde749a0926303f77626b',
    'polynomial.scaled_binary64_v1': '4dec058ccd16b67710887e9ba644edebc00aeeb8504df5fd9b64d37409c7ca95',
    'thyratron.ge_2d21_formal_v1': '0933e3512769208542963c835cc9416dedede8c10a1792646c28adc0ca6c8f79',
}
PRE_CUMULATIVE_M17_M22_SELECTOR = (739031, '051b7d81c4418bdec2065b7dada5116e16a6226691364f3f7712413b144f892d')
CUMULATIVE_M17_M22_TRANSITIONS = {
    'core/mathematics/ast_lexical_algebra_v1.py': ((10461, 'b75b3855e5a9c9f7d69384a125e07e64e6f8257a9824041144635de1d51867c3'), (11413, 'bf279f61d6bae20f415a11ff40440a2a5a8665a379efd3ef132879c2a8c8fd5b')),
    'core/python/gxtxt_function_execution_v1.py': ((40271, 'f9f929fced24175c36bbe4771fa2a7f095df206accef787d1ef23a9f271ca3e5'), (42032, 'c079a5c8c6341fe61f0ef655e245931fd7089ac28cdf3abc5f1b62dc9f63c4bf')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((13422, '5909aee4cf04b58f0f55aa5954e2432ef1b59bf94da5c4c5bec49fc2e68aa4bf'), (13751, '726a64ba8fad2fe9f8009874271e7fa2dd5bb8641b918ce521c37e7de0421bfc')),
    'core/python/gxtxt_function_object_host_v1.py': ((49106, '8f5aca0f360c93d7f29655a322e209fcb9c2c12bad355b92fa5251fed4e7bec9'), (50309, '0de21ce57fefad54888061302a8e141700b4bac0cb36d5573fff3f067d3a5cf6')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((23934, 'f94134533396593a1ff45bf3ab1f43a92c2f135a45fffc300d93fa58b1c32b5f'), (24133, 'fc8a9521aa39c651b91a7f94a466bec37a99793d5f03948a3445c22dc49f86d7')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((32742, '4afb4306e149a47567c2fafa83e4f13bfb4c5f51ac4fed76d93996fb8d895158'), (32848, '482d18da6fe028df7f9c34a999be558e03635ba37e1665ed37603b566e52bba7')),
    'core/python/gxtxt_script_bridge_server.py': ((78460, 'e84834527a222c8c02784d3914eeed2b5e4d7befefc6670badbba500a5534814'), (79674, 'bf1c95fdfbb7718a936f3b136ac612efb6888e89a1a04158885a527b1263fd69')),
    'core/tcl/mathematical_canvas_v1.tcl': ((41856, '02ad762185626c4d2c9e1be962cac7692d3e495b818f69f3654938656fa56de1'), (42549, '229742604c48094285de2d26d6acb016e38aaaf8bffb3527590eeb81b753e678')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((869243, '100eb8e0bb4d8d7605813e1a9f01fb3376fb0de67fb759a3b15a7c56aeda7296'), (916914, 'edf9e4f39a41dee1cab32ed9c67276820f1af97c4333ad4ca234b1ba74d6edc7')),
    'core/tcl/mathematical_worker_v1.tcl': ((43654, '23e6456b2b022c64412ee784791a37b5bbfb9042c8659e66e9ecf35a0946fba3'), (43867, '9cbaf24f3e3700f31cf15448b9b409213727bf817fa86a718cb8806956b46be8')),
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': ((30098, 'c31de9d27a3723086ee0fdd4b3465bc9d1f856cb63a4576254dd00210a49aab5'), (30882, '1b717fe8876fa33e8ec98b5ea9df0d2d2ee23f1842063839ce255358cfee8cf6')),
    'core/tcl/project_experiment_management_v1.script_bridge_policy.json': ((35757, '9909bb5a6cbac3fb0b46a52da50c99c81c0995a32364bdbb14a68e9c6b259c1a'), (42023, '29adec7ad10eefa22cf3859f8f80afc77a0f10e4df0120dec5ee8714351c0569')),
    'core/tcl/project_experiment_management_v1.tcl': ((59093, '415e2fbabcaf3565add2ecd46e7d5cf0314e0a852722cabab67f36cd9ded7cc5'), (59395, 'a536e68f10b402c25803c1d093e1eb034453d73f8076e3e479b7367b6fa4f1da')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, 'f772c54e8fbdecbc0f5dba9c0db1df7fc307ccac7faf7473855cfbc3c7d59deb'), (14312, 'cd13219d7970c2542cad06eb202f856c4fd4a4989047665fade4948a9da0391e')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, 'f772c54e8fbdecbc0f5dba9c0db1df7fc307ccac7faf7473855cfbc3c7d59deb'), (14312, 'cd13219d7970c2542cad06eb202f856c4fd4a4989047665fade4948a9da0391e')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((38602, '273fc536cc6abdf9ac0ef1573a89ad4cf8e3b00c1505e9bc9228f96d7c012ee7'), (40164, 'fb196bc7e2d8888f68e2966e2de2742925be226a9d889388dd7cefcff9ce916d')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((83683, 'b9efb5686a439c95e6cd77e0bb25b651bc253ffa571322a256f867050e316a29'), (87588, '00c529ea5fc51c721f5fd5dec19e322657f22e155e5a24f1a796012a3882c854')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12431, 'b86efdc3ef9daeddd0a8f47985919d7c1e59923f1df9dd18476f4ba59d977314'), (12662, 'a94429a58eb8265706ad4924fb010b3f04c38e8a896d256d9f15d2f6c880ace4')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12431, 'b86efdc3ef9daeddd0a8f47985919d7c1e59923f1df9dd18476f4ba59d977314'), (12662, 'a94429a58eb8265706ad4924fb010b3f04c38e8a896d256d9f15d2f6c880ace4')),
}
PRE_M22_NATIVE_SAMPLE_CATALOG = '3ee62755e9839a670819fb30d5881204f713c48618f517f1f40f1ee296377e5c'
PRE_M22_NATIVE_SAMPLE_MANIFESTS = {
    'function.accepted_polynomial_v1': 'f0aba5bee78cbd4f4c13985ac1a9868569601e81de7afaee712045eeebccdc11',
    'function.finite_sum_v1': '2820035f00331f29534d2545e282610d87a5b37add82d10118a1d194091509ec',
    'function.fourier_partial_sum_v1': '800c380372fb1d4404ac34d39076a5e848a84937a342ed273201a83d1021bc18',
    'function.functional_series_v1': '1a8baa3552e6a0b37bf0402a653e31ec1e12a68febdb46541690b5cb164a5825',
    'function.koren_static_6bx7_v1': 'f075f34795ab4e36e7da80fb2cb096317873375d15cb51b971ae4afcaa68f5e1',
    'function.laplace_rectangular_pulse_v1': 'b3d5644359bd91fc66e3068d623df9d85fba440b59174f5e509c02b62efff7a8',
    'function.physical_surface_v1': '5477187a9e85b6861600ee3359fde6391f8970f4e762b8bb2d00b06c5b2fb299',
    'function.piecewise_real_v1': '9f182591055a1ed2db00002d61b5c31a10d19d104ac5b55d1e1f76d8e1a9b99c',
    'function.quantity_nested_polynomial_v1': '7789cefed6606b38433cfa4a7d14b2c266f5f7409a4eaa97607ad9762deb8f65',
    'function.quantity_pointwise_sum_v1': 'b8e9b8e2f15fac38dcc52de4e39b06b1282251cdeb426a266f13b7db3a24c558',
    'function.quantity_real_ast_v1': '210ac3a419ddce53974c652da757f554dcab4fc02cb083d4a110df1f44b84f73',
    'function.scalar_real_ast_v1': 'c9f27c0fdccd5e3eb2f5d62488e37311b7d953afa2a98e8c2bc92b53fe816c1b',
    'function.variational_quadratic_v1': 'c7cc7479a90022163d6fd4a70221d0337aaa53f78276e224479576a22c33cfbe',
    'polynomial.scaled_binary64_v1': '188f643d94d3690c13fbaf4d008c087cdceffe2c25f3eeb6eb4b0edfa7120db5',
    'thyratron.ge_2d21_formal_v1': '7c4de869fd616da3f593b5e6fff8998adb491677f5b510fd2d55dcb92848da92',
}
PRE_M22_NATIVE_SAMPLE_SELECTOR = (748716, 'abc9e56a775778c6fa961011acf513931c26c87c71c19b969cc441564b6f659e')
M22_NATIVE_SAMPLE_TRANSITIONS = {
    'core/python/gxtxt_algebra_samples_v1.py': ((24413, '51cdef3b6c1c0b2aba51965ae5bf4dc6adefa1b723f0a9cdea29f4c19bc871e3'), (26967, '6e2a35bb6ddd275fb222a30c70843e5b53988c603460325d871f8157176c0d7d')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((17320, '4c91b10434947be2143ddf6d78434dc02bc7015869ca8baab7762f854c33e7b0'), (19370, '00e88e59e70a1b9cd25748442dcfa1447bcf5cee27971403d4dd5d1f87f8149c')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((231578, 'e120816f77e0ee4abd7267854f193d35848a78ff893547b6ca1d5cc57d2d3c43'), (232381, '11973210c98764791a42416c5829eb5081338378d611ca212523684e2c50c46f')),
    'core/python/gxtxt_script_inspection.py': ((55204, '19a869ccb46bb5a45f09d1063154013dcc07fcdc523f422193111aebf99667de'), (55767, 'fcb28bb05f54c5e5b60956593e84e3f2148ccd1a369b239626ef559750b8435e')),
    'core/python/gxtxt_script_inspection.script_bridge_policy.json': ((12799, '3068e634f1b8159134363344299ac59edc61bcab1ce892330e7b47015ef7ab2c'), (15087, 'b424fd3e3303bf77d81266e34016fb566a4485ae465415c17ea08471d5c41ece')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((692944, '5b3be03e3c493893702805b5cfec415c619609e16982fa4daee79415d899799f'), (694423, 'a4533f3544f5b2368cc271820d921292d5d6459fc1c323812a7d4f2faef7b1da')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12662, 'a94429a58eb8265706ad4924fb010b3f04c38e8a896d256d9f15d2f6c880ace4'), (12662, '6eb5bc000a45c4a6e33fc32d6e1bc75275ac57501075dd502dbad1a5e2a574b6')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12662, 'a94429a58eb8265706ad4924fb010b3f04c38e8a896d256d9f15d2f6c880ace4'), (12662, '6eb5bc000a45c4a6e33fc32d6e1bc75275ac57501075dd502dbad1a5e2a574b6')),
}
PRE_M22_LIFETIME_CATALOG = '3d958ea2e853aded28dcde084a401d388677f26a5dc7e2d27f87167b78e12040'
PRE_M22_LIFETIME_MANIFESTS = {
    'function.accepted_polynomial_v1': 'd81006ff1c09136b1bbce460f79fad50f9a191fd8f7c6b69f780c1acd9613528',
    'function.finite_sum_v1': '6f97484842667d8ceab866bc617104bfc9e3acf17275e9dbd09b4f289259396e',
    'function.fourier_partial_sum_v1': 'd3ba3da615342c6ffdd81d91aacacafa48ae846704aadccd0df1a8904bb5c234',
    'function.functional_series_v1': 'e7e4bfc8a69d5854d928c7fbd58846c2b90e31520f9a80563aa559577c182a99',
    'function.koren_static_6bx7_v1': 'ff4f5726f3fe36493fd2d3a9320987167d3aba12018d998966f87da8bc91943a',
    'function.laplace_rectangular_pulse_v1': 'f110659b0bf2c82cedf81af0f991e71999e57ca353afa29e01c9ae4575c1affd',
    'function.physical_surface_v1': 'a7063a3cd829404e53b9a4fb231efb20b146f8054006608916f11ad7a62a151a',
    'function.piecewise_real_v1': 'fc78348cb9cc7593520fe0954b5d0a010db7f758d373514d14247dc968903d83',
    'function.quantity_nested_polynomial_v1': '020e57c192e8d90a9bfd44fb89ae7318c52e3c8e47550b89b5e8d145c32ef0f0',
    'function.quantity_pointwise_sum_v1': 'd2f74eb85e00d06edd5ae20ae40a6c6e7ace67803bab49781142a629d33bf310',
    'function.quantity_real_ast_v1': '5f61375ed0438fdd13c61b69a8658fec7419f93ee4e4208b2e26fb3904b904eb',
    'function.scalar_real_ast_v1': 'c5664bb55567a27568efb6fe80474a486bbdc57e8371d10dc55768d9041bb2ef',
    'function.variational_quadratic_v1': '6e77e21051e051f096c5a457bb178b5b609e11809c44c89feb6562c15a6278bb',
    'polynomial.scaled_binary64_v1': '0816bacc0fc34d5ad2aa34f3205f96d348742c342db587c6ab4ccd6bddf0238d',
    'thyratron.ge_2d21_formal_v1': '2e04e5223d96b0801e6c73d1c0602379af1a57ae9c7a061479727a753ce06389',
}
PRE_M22_LIFETIME_SELECTOR = (754036, '9a00f8428f2b051c10df8fb1753a215937089ce3061f6c8bc1a4ac432fe086b5')
M22_LIFETIME_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((50309, '0de21ce57fefad54888061302a8e141700b4bac0cb36d5573fff3f067d3a5cf6'), (50698, 'b4c1b71ff758fd786f71b19c32c3163bada4f8ab537fd7d41b0c5e8d06a84208')),
}
PRE_WORKSPACE_CHOOSER_CATALOG = '1adaffe6b17e033ed244ac534b2ba90c4fd824e22d964191795ecededc97bb97'
PRE_WORKSPACE_CHOOSER_MANIFESTS = {
    'function.accepted_polynomial_v1': 'a3654c27a73a6d578795d9766d17c65b807d2dcd373c810ffdd25f15b4aa55bf',
    'function.finite_sum_v1': 'dbea31609fb4c1f1db8ae418a15f2b2c7036857f5989bc76c2ff191654cf8fd1',
    'function.fourier_partial_sum_v1': 'd193286ca0faa5a91cd9d0fae79b74559a7d9f7e94460df15583278873c60f3e',
    'function.functional_series_v1': 'cf9e963f59c6b8b4a4fb8302e2ce7dbb27b43df2f5c203eed34fcbfcb3c5a62f',
    'function.koren_static_6bx7_v1': '4973847d3a4ebd9e0226f185dcc8a200b6542a505f197f717a6d6aee4a6a0977',
    'function.laplace_rectangular_pulse_v1': 'ff6a165547b793b818886ebdb2f4c8865192be29f04d97089762c170b5583389',
    'function.physical_surface_v1': 'a9986ba29ab35c820fe74396b861448e4fea472d8d1b5a6bc01f2c9329ce44b8',
    'function.piecewise_real_v1': '44736e3f2101869354e3eff909da17081a60a38897ee5cc704d5f488be69cf77',
    'function.quantity_nested_polynomial_v1': '96b8e823fb0a1d3de64e52bacdf5fa6b0a064c5a81e257910d648de7b79c9d91',
    'function.quantity_pointwise_sum_v1': 'aef24ccef4495db63c467abe7be3a7bd59f77709019fa1a076bb3b7c9e86362b',
    'function.quantity_real_ast_v1': 'c6ee664b02b8255a94a22097b151a3b58056b0c577c497c9d2f1df5ea4beac8d',
    'function.scalar_real_ast_v1': '8566295ac0109bd58c6468bfc551106e479eea95a0c3efcb82ee6d649cf014da',
    'function.variational_quadratic_v1': 'c396173005a0360a96ea5c7dcd5ae5f24f9cdb9bbd8b3ac7ed3732adfac36c93',
    'polynomial.scaled_binary64_v1': '53e582787d9ac9706d42054e62c664da97dd9a00674512a6851217efab915cef',
    'thyratron.ge_2d21_formal_v1': '3c41b2e780f8917dd5b33b663a2696ba67aff5a1fa013332e02544f41c400323',
}
PRE_WORKSPACE_CHOOSER_SELECTOR = (757321, '426ee5c719e6f956aa5895b64e297cd9bdf97f6c42e2ab18e8cf2efcbc4a1679')
WORKSPACE_CHOOSER_TRANSITIONS = {
    'core/tcl/workspace_profiles_api_v1.tcl': ((18165, 'ce3d294f4182281ce2b1f7b38dd4e158cd5c7bfec4b475fb5fbc891d1bf7bcac'), (18322, '13bed2fbd33c0d21c348e684860110a9bd88aa30e53b5ec25de25030ad3d5cd9')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((12662, '6eb5bc000a45c4a6e33fc32d6e1bc75275ac57501075dd502dbad1a5e2a574b6'), (13002, '83122ab6483c01f0354c5555cbe57d9a2e3062e38eb092c773e3dff68f0950e1')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((12662, '6eb5bc000a45c4a6e33fc32d6e1bc75275ac57501075dd502dbad1a5e2a574b6'), (13002, '83122ab6483c01f0354c5555cbe57d9a2e3062e38eb092c773e3dff68f0950e1')),
}
PRE_RESULTS_WORKSPACE_GUIDES_CATALOG = '71d9c199b4a69a0313bf194dfe65ad2a2cce4a9e972c6f4d3998c364daa57d04'
PRE_RESULTS_WORKSPACE_GUIDES_MANIFESTS = {
    'function.accepted_polynomial_v1': '923a957791e741e3fee27dbbb050eca87effb175851d8474abe58f1e87550b86',
    'function.finite_sum_v1': '30431474f4852213bd3347ab14c98e98fed350ba4c3caed6395ca27bb07a5009',
    'function.fourier_partial_sum_v1': '0be5ac9d28c520637e38074d1c336abfb8b0832319c8dae976b152ce9d6e636b',
    'function.functional_series_v1': '9be4d1d47c54e14eedc4c97928e378972505f7e05c25b8bb2f9ec68d03c19581',
    'function.koren_static_6bx7_v1': 'c93403e02c1abc7184e4edc82487ad33aa8a2287bbcf89aa541acec14a2d318b',
    'function.laplace_rectangular_pulse_v1': '5b33e177b0dbd4fe6e5a62d4fff60dd832656c95177c95351b461e8250a71359',
    'function.physical_surface_v1': '760002e56bac52e7886bac0f29ea9abc91bb2a739828849161f89561a7a41d43',
    'function.piecewise_real_v1': '77c2ab3d0440e745647cbb34d82f454848bfc6216a3bd112b066b98006038100',
    'function.quantity_nested_polynomial_v1': '11c8da61b87873bb9c615bd83af44d549e463f82586865e32a9930bd8ca7cee4',
    'function.quantity_pointwise_sum_v1': '23ba9ade1f39e0ad4770b049c033fffe04f151a0e3d68a29593d1387fc39bff6',
    'function.quantity_real_ast_v1': '2cfecd9230350f41b7262f7154b8b0a9aa699b62b6c1fa321ffe209b2fe24cdd',
    'function.scalar_real_ast_v1': '239c35524d8954b7467c54ddcf6ac00efa45d9e0a743d2df4a374b665893fc61',
    'function.variational_quadratic_v1': '4e02354bb44d56a3f3a3e17a862feec049b2448eeea4c70117c911a82e49c469',
    'polynomial.scaled_binary64_v1': 'd82de665d840ac9735dac148109e3ade2946fc4104bf35fd3a4b41b285b224a3',
    'thyratron.ge_2d21_formal_v1': '24f46bc95e47b6ba9a98de726f16ab73bc4c72f1f089ffc41c167e4b708052ac',
}
PRE_RESULTS_WORKSPACE_GUIDES_SELECTOR = (761168, '401f3dd06f008f315ac1d4f739ee9cfd4e3a78631a12ab6aad99fe9f3a5f5a60')
RESULTS_WORKSPACE_GUIDES_TRANSITIONS = {
    'app/gui/results_page.tcl': ((9681, 'e7cfa3ab3869a1423b8ddab13fb721d6d42c78baea4bc9c093da5ca14d02908f'), (10047, '649589ed6c1728a9d72d28a26f1c4c4b0072e120c0a57427659e1100ca71a242')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13002, '83122ab6483c01f0354c5555cbe57d9a2e3062e38eb092c773e3dff68f0950e1'), (13129, 'b08e60c9c95c5ca02e151bdefa9cc8aef4275496000dcea768e81dedbda59c0f')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13002, '83122ab6483c01f0354c5555cbe57d9a2e3062e38eb092c773e3dff68f0950e1'), (13129, 'b08e60c9c95c5ca02e151bdefa9cc8aef4275496000dcea768e81dedbda59c0f')),
}
PRE_NAMED_MODEL_ENDPOINTS_CATALOG = 'f79e657b02aa893b20671ad6ef6f90949b85b536378befa05ddf774ff65f1c9c'
PRE_NAMED_MODEL_ENDPOINTS_MANIFESTS = {
    'function.accepted_polynomial_v1': '271c942669415ff380559b0f01e6dfd05ad72305188e5dfc41c3203c821e9f5b',
    'function.finite_sum_v1': 'fc9925c2447c8d987642478bc5c585f730e6ae90c061d1c0b33a1811ca5ded67',
    'function.fourier_partial_sum_v1': '1bbf1ef837630ea1f1b061c7ab706111d0d0bd39297476efff1c5f60b682ee3f',
    'function.functional_series_v1': '1860a9b10d7dc11e656cf31e1bddea582c7efa70cd0904fd0e6622a7bd363144',
    'function.koren_static_6bx7_v1': 'b268ce6f156c6177d52c98847af5ac84001d4c2d86489b5b30164182e55eb0df',
    'function.laplace_rectangular_pulse_v1': '97b899124061a1671498dea3fecd6d5c4af7997b3e51d33a222fe4ecc4161c50',
    'function.physical_surface_v1': '49ff710597bd50a8b4fb69e3a30ad1a537787ade563ad61ea2a6c30975474c00',
    'function.piecewise_real_v1': '5308c97e63f6dcb36f0ed27df470434c4088f6c9ba0f1e7f61a6b66e1c255590',
    'function.quantity_nested_polynomial_v1': '8a7617e4ab4f1fe3f70c45717c9127ae4e224e059ba9a0c4c4fa99e73b30bb74',
    'function.quantity_pointwise_sum_v1': '0c7cf70433ca0bb5bb51e48c6da484228f1b93929f24c0a2ee0363d45e4ba8ee',
    'function.quantity_real_ast_v1': '92dca5340f00500b736343f3d25d0e4329ed721cdfdbc25fc00eb1c6af0ace7c',
    'function.scalar_real_ast_v1': '5dffbed5f920ed7142eb0f8faba1658270fa09d5c7df43874f926def8820ddac',
    'function.variational_quadratic_v1': '159a9f2421bc58bd8556b9be8ff452f558ba0ddf3a1a8837fc4dca5cc9cce37f',
    'polynomial.scaled_binary64_v1': 'a0c911f5b2127f7243702ea6104ebfc5934997b45452c135783b6017004081a6',
    'thyratron.ge_2d21_formal_v1': 'c70e5f5f67151e06bda0871c06652d488f96e4f19d37d66609804e88dc250df8',
}
PRE_NAMED_MODEL_ENDPOINTS_SELECTOR = (765182, '4f8b14e97202a31863c699ebe2958a3339ac7c09f4a25dfc7691508d5a4400e4')
NAMED_MODEL_ENDPOINTS_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13129, 'b08e60c9c95c5ca02e151bdefa9cc8aef4275496000dcea768e81dedbda59c0f'), (13129, '88408b24e17e2a321a17f0b8aafd44e43bee9f2359e04f336340396c891abb91')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13129, 'b08e60c9c95c5ca02e151bdefa9cc8aef4275496000dcea768e81dedbda59c0f'), (13129, '88408b24e17e2a321a17f0b8aafd44e43bee9f2359e04f336340396c891abb91')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_model_tk.tcl': ((68176, 'fcc6b7867bfcc6be93b1bfdb5d1f4696017a633981ba37e8b3926a509d02fdc5'), (69159, 'e351039c5206b675c7134a4a9451c5cbb6075598d83030eab2b4ed0065d46d44')),
}
PRE_FITTED_POLYNOMIAL_STUDY_CATALOG = '0933e0931d004ee6710abfa14737892a3325e55bfd7d929d22ec0691fa86a784'
PRE_FITTED_POLYNOMIAL_STUDY_MANIFESTS = {
    'function.accepted_polynomial_v1': '581bc313557d8b86d2b7165b42e8d1113bbfbc37c98eae8f3cb39898d4d445ae',
    'function.finite_sum_v1': '582100e49313e6311c35a015c8d207f02eb8f2d861fcf962158435116b2562e8',
    'function.fourier_partial_sum_v1': 'e01e0eb3b6b79ab863b5a86966ff1439b916ead33ddd254b42328abc130fcf26',
    'function.functional_series_v1': 'a4701088adf8b42cdfd8bb9d766e8511dd14d42d460d2a757b0803c6f829bf8f',
    'function.koren_static_6bx7_v1': '5663016609130e2c6bb317e25466e67c7174d0f579fb67ddc04483c0fbf4b3da',
    'function.laplace_rectangular_pulse_v1': '8f3d1746af4b2440ca4c09eddcd771109eb75c521d1f20ed375a569f980162c2',
    'function.physical_surface_v1': '5fa4b0f98ebeb728622adeaa37d0aa659e6a44cafcbdcea5fb95aafedcb0b4d9',
    'function.piecewise_real_v1': 'fdfca0811e22fd42745560ec322b5b9bce709628d1e1132199454a9fd02db9c3',
    'function.quantity_nested_polynomial_v1': '5961fd954a1c290221b277e8ee7ad305bd87f236cd046fd798690219b89a6cdf',
    'function.quantity_pointwise_sum_v1': 'ec6130902e8b5dcf1b312dbde5cab0c7e56248ab5685ddfe7864bc368131f267',
    'function.quantity_real_ast_v1': '003f05085f0e3ab4d4260c92266e5821b10e832e3307de1721efe05424bab863',
    'function.scalar_real_ast_v1': 'd52b160d3c8cb773b791b6b4642d4f794c9a57a93dbd4b190ee4fcf8fdf2e7d7',
    'function.variational_quadratic_v1': 'ae09dc04e83778445e9494d26a171084ccbd1eb36c64d55d388934230dbcad4b',
    'polynomial.scaled_binary64_v1': '05261bf9e3a5ba56cc4d48cbd4f21cc89562a125c36b3370f18e4396e87c7c07',
    'thyratron.ge_2d21_formal_v1': 'ba023bbfc209d7227926ad78e49295e0b862715e0a163307b8bebad235af4ab7',
}
PRE_FITTED_POLYNOMIAL_STUDY_SELECTOR = (769166, '24f7270e87ffdf436d10e6581150b0c5bdc0bbee376d41e9d4cec092d0750972')
FITTED_POLYNOMIAL_STUDY_TRANSITIONS = {
    'core/python/gxtxt_accepted_polynomial_evaluation_v1.py': ((9847, '0f4a48db2d50e936215c94040918114a1e3d92f59f382478fa38da77982b40e8'), (19884, 'e1ebef1aa787685f5094ab5d57ee37988a59866a43463c4719c164da6b6dde14')),
    'core/python/gxtxt_function_object_host_v1.py': ((50698, 'b4c1b71ff758fd786f71b19c32c3163bada4f8ab537fd7d41b0c5e8d06a84208'), (50727, 'b533e63187b651f8fab613231691edddd88331dd4b77df82128fb27ab610b49a')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((24133, 'fc8a9521aa39c651b91a7f94a466bec37a99793d5f03948a3445c22dc49f86d7'), (24191, '2dbdce1910064f25bddfa64dbcdabeeaffbcaa4a32d93c63ba12223142e70518')),
    'core/script_bindings/mathematical_model_provider.py': ((33380, 'a3bcf3d407b3cbec5badf7e9e3893f5406ee0c2e2a29ab877eb70f4666bc1b63'), (34980, '803876b97a00117a258a333a3f32b4d12eb6a77d1ceb67861a7a3967b400e240')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((243103, '886374d092bb5f5e1fea19033d5b52fac7c913960d32b3d7c9608425933ef0c6'), (247305, '17913e7ad383979c285fadd49ebc51f35963c149cb8d212ac137f390a97f13da')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((916914, 'edf9e4f39a41dee1cab32ed9c67276820f1af97c4333ad4ca234b1ba74d6edc7'), (921418, 'd782d8218ea2669b73f9ebf78f9c3e63cecb4d65a426ed3696f93190cd3ca43c')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13129, '88408b24e17e2a321a17f0b8aafd44e43bee9f2359e04f336340396c891abb91'), (13232, '48b6ececf13148553b362839085ad31a7dd8825192632d8744ef936af269d39e')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13129, '88408b24e17e2a321a17f0b8aafd44e43bee9f2359e04f336340396c891abb91'), (13232, '48b6ececf13148553b362839085ad31a7dd8825192632d8744ef936af269d39e')),
}
PRE_FITTED_STUDY_ADOPTION_CATALOG = '9561aef52a574804d5e002660e4b7d758f0e6c7773cbc96d7a7993eeea281063'
PRE_FITTED_STUDY_ADOPTION_MANIFESTS = {
    'function.accepted_polynomial_v1': '18c21624b908698de792a0a5bcdd91a72114439a7fab30f545dc67bb845a0202',
    'function.finite_sum_v1': '55ae57a095cae1817fdcf903701cb899475d9305e483cc3b1f4181684c154f73',
    'function.fourier_partial_sum_v1': 'ffbd5242556d82d64e983adef0a32af35a3f03fdbcb7daa95173039e72904442',
    'function.functional_series_v1': '313b7f03108571872fac16bd98983b537231ecf5fa6749bb51937ee25a8e58b3',
    'function.koren_static_6bx7_v1': 'e8f24b1320cdf3087fc1d8fc24aeeaaddb161fc83389794f522ac6a928641fb5',
    'function.laplace_rectangular_pulse_v1': 'dc5c9db1c7fdaa867d5998a7c4a81d7fe1ef0ce3772174218e756ad9a33275f5',
    'function.physical_surface_v1': '64111b5c6cb3dc1886493755fdf00eda7c2af70afefb82f0f5b073c1b7f65b9d',
    'function.piecewise_real_v1': '5b1f2c241f38ffbcd7056af18d6117191760315c6a2b073d21bfeef275b599af',
    'function.quantity_nested_polynomial_v1': '665db36c1a91b3168fc70dbfa022b68f3c7906ba333e3fee36fd42e3a20b006f',
    'function.quantity_pointwise_sum_v1': 'fe3e87e79d9794165d6939a579dd6570f5febe2bf9564ceb951a101bb186cc2d',
    'function.quantity_real_ast_v1': 'cdbc963c95943a61e43867df410bf62410c723c453c4ca9df34d7d1b753580b3',
    'function.scalar_real_ast_v1': 'f03cef57de50c6a0ef6b21aff363a8aa846b68fa7d9b6146b961283d7a90c6c9',
    'function.variational_quadratic_v1': 'e5365085190ab309649be9c015a473f380e88632f66efcb4397f80ba1def6f32',
    'polynomial.scaled_binary64_v1': 'edf1f4586a845feb434ff1c0dbe4c984aeccceca8b8527dfdfa681a0c92c5700',
    'thyratron.ge_2d21_formal_v1': '9821a0a72c766d5b603a418b6a70800f98cc5f48cfa3b0bd8794545c6c94a602',
}
PRE_FITTED_STUDY_ADOPTION_SELECTOR = (774276, 'aad3dc471c860a5d5cf70afc001fd3409a773aa3e6eabea07b99a448d8e4700e')
FITTED_STUDY_ADOPTION_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13232, '48b6ececf13148553b362839085ad31a7dd8825192632d8744ef936af269d39e'), (13232, '96641986513cc9dd5d3c2c223cf779d82713d141a785e9e0a02659b429e59382')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13232, '48b6ececf13148553b362839085ad31a7dd8825192632d8744ef936af269d39e'), (13232, '96641986513cc9dd5d3c2c223cf779d82713d141a785e9e0a02659b429e59382')),
}
PRE_FITTED_PAIR_INTERSECTIONS_CATALOG = '16dbf5b5e036819112857cfc3ad8a00611fa1f18cb6fad849869c9c7781008bc'
PRE_FITTED_PAIR_INTERSECTIONS_MANIFESTS = {
    'function.accepted_polynomial_v1': '31b2307b1f5481a6ef010f76335f9a4e4695b25224770ce9c009274e15a2372e',
    'function.finite_sum_v1': '5b49a68d98d4c31bbf63dd348c8214ecf6e5a4803aadee689c4b42fb4329d460',
    'function.fourier_partial_sum_v1': '1885a9cdbd5ff9f73a413ba0ec0f5b455ca8b118a6d6ff16c7ca66a3a7e1e76b',
    'function.functional_series_v1': '769e550f4af32e759226d5ca733c3afab9eb47e859ebdfc4bc3539ef0b697fa5',
    'function.koren_static_6bx7_v1': 'e68d6ed0aa93d14beb77d64e15465b8e5fdde5ea2a76f2991ba2137783a6b93a',
    'function.laplace_rectangular_pulse_v1': '61497e7a95dc1b19b443c6532f68850e4b2ec242d38bc9045b3cafc0c3183bf5',
    'function.physical_surface_v1': 'f235359ae7fecb4de3ae666c1e48752e38e11cc19e78e088a55534f5df886ed7',
    'function.piecewise_real_v1': 'cd5ad0b5ab71e33d259228c232144357787d9af36032d3253aacea1b8f564119',
    'function.quantity_nested_polynomial_v1': '88b72373691cd038fe0eceb621cd7f3daa52952bbd354de1fd5d11c75dd0a0a4',
    'function.quantity_pointwise_sum_v1': '0199bf9bf33c8502dea05bccabeb478b34c8221f58e35e657919ef621fbd24ad',
    'function.quantity_real_ast_v1': '91a5a1d6b013724c43c444e4df2de82a939bbacac2a39e4e16e74e23be4a06a8',
    'function.scalar_real_ast_v1': '9c3a558c4b478826bb3649d9854c7447e0293db304f01083d904bffe37b9a73a',
    'function.variational_quadratic_v1': '5fc9c90f6835b3d7513dfff0c57eda25dbc282572bbe3cc302e829affda69a06',
    'polynomial.scaled_binary64_v1': '2b55b72f66409aef202f139bbefc2dc0d8e061957bdceaca3d575eb8c608455b',
    'thyratron.ge_2d21_formal_v1': 'b62d1cc3975b12cbb784975239d0e012670f8588fe03279d1035b1f050051356',
}
PRE_FITTED_PAIR_INTERSECTIONS_SELECTOR = (778025, '15e41765c486404c2d85c266e77dd26956bf5351d704a5d5a7659a058b6b8b36')
FITTED_PAIR_INTERSECTIONS_TRANSITIONS = {
    'core/python/gxtxt_accepted_polynomial_evaluation_v1.py': ((19884, 'e1ebef1aa787685f5094ab5d57ee37988a59866a43463c4719c164da6b6dde14'), (32805, '07888a69c3cc71bd75f677260492c602777f41af8bc1227c11290f51fbdf7335')),
    'core/python/gxtxt_function_object_host_v1.py': ((50727, 'b533e63187b651f8fab613231691edddd88331dd4b77df82128fb27ab610b49a'), (50770, 'fb3d466ba641390987520ceb5c0413709f513b77e90f7b35c9f5f7360a6b6cd8')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((24191, '2dbdce1910064f25bddfa64dbcdabeeaffbcaa4a32d93c63ba12223142e70518'), (24277, '61228749ed09ba4d4c7aa71463f00a382a46f07c4e30ed6171dc9d4e94feb1c7')),
    'core/script_bindings/mathematical_model_provider.py': ((34980, '803876b97a00117a258a333a3f32b4d12eb6a77d1ceb67861a7a3967b400e240'), (36533, '4841df871b804128557d7212dd69cfc98706260e70831847d1902711b5015391')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((247305, '17913e7ad383979c285fadd49ebc51f35963c149cb8d212ac137f390a97f13da'), (251603, '13ada0f59bb7928369cd6c4c4d0e0266164ab6c01e395d793c97405f0f64ddaa')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((921418, 'd782d8218ea2669b73f9ebf78f9c3e63cecb4d65a426ed3696f93190cd3ca43c'), (926018, '3d7500f30e1eef11fd4f2899431c3716186328cd7fee68503d8c8fb275dfae14')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13232, '96641986513cc9dd5d3c2c223cf779d82713d141a785e9e0a02659b429e59382'), (13461, '107ed56a1749bf57314026887a37c5a236250b8a441b9146d934728a09d40299')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13232, '96641986513cc9dd5d3c2c223cf779d82713d141a785e9e0a02659b429e59382'), (13461, '107ed56a1749bf57314026887a37c5a236250b8a441b9146d934728a09d40299')),
}
PRE_FITTED_PAIR_CHOOSER_CATALOG = 'ad280b5121866bbb77ee879d33321881b56f0bdfe248c4514d382f72e2f99028'
PRE_FITTED_PAIR_CHOOSER_MANIFESTS = {
    'function.accepted_polynomial_v1': 'e6113f83b9f7f221102d33f3c47afacfad7599055d9d88d3eb378c800d1797c2',
    'function.finite_sum_v1': '19e78e5682efa22867285c594fe59e7a3b41bb9712d9424bef2d2bf773defb83',
    'function.fourier_partial_sum_v1': '91526822ee67f5cb5fc45ea8213ae14470bc7f53b7140688c48000b869902e9b',
    'function.functional_series_v1': '5bc80cb105c09fbe6eee091307ee1984dc2a49eb39574fdbaeb1085158a9263c',
    'function.koren_static_6bx7_v1': 'ecd60acbac6f8e3aea081474a4dc8d03c62e0679c1f82fe6e799bd223e095897',
    'function.laplace_rectangular_pulse_v1': '0ae8d29f55e2e9a130f57d8864dea9c4ab562bf1c9cb972f4d41d36d506f470c',
    'function.physical_surface_v1': 'e131e0dec56c92d554667126616333b528680dfca6c2450d0ad50a639ba512e9',
    'function.piecewise_real_v1': '96e86e3ba70c5b06da5fe22ef9c3f1d9f9a846b015bba187ae12f99bd63cd835',
    'function.quantity_nested_polynomial_v1': '55fa444dfcc1eaa521a0c4d3baca90d924129206c30afb376f046eb2a87ae2dc',
    'function.quantity_pointwise_sum_v1': '5492ac545151ff2d26316034de3b6b614186c8b1cb8b77778a2b76e3ef786cf6',
    'function.quantity_real_ast_v1': '425eced6814052b5dc628a7db6407caf41c1383532e2e241a48ac007a178fed2',
    'function.scalar_real_ast_v1': 'e37715ceef453b2ce3e2ea9914d86b17c1f2129b88a5c712d02759dda64414e0',
    'function.variational_quadratic_v1': '8a389f02c4bf0a3b34be60f0a9e4f20439eed3633f88fd5a934776cc48746a7c',
    'polynomial.scaled_binary64_v1': '9b10a1b5f4c33406181f4c7b28c0460ff231efae3c19c2724095ef10255d04ac',
    'thyratron.ge_2d21_formal_v1': '2d0d82493fb0481e398e3471d66ee364f050b43043c5494bf8e59d066449b5f1',
}
PRE_FITTED_PAIR_CHOOSER_SELECTOR = (783188, 'c7d1c17df90de1c0e544cb370301f1eaf2ae76888f19823c4d7d2842b2c88b28')
FITTED_PAIR_CHOOSER_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13461, '107ed56a1749bf57314026887a37c5a236250b8a441b9146d934728a09d40299'), (13461, '27a293c6c1ff8306251572268e7205b4d173fab1fac2298ae43a241013aef623')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13461, '107ed56a1749bf57314026887a37c5a236250b8a441b9146d934728a09d40299'), (13461, '27a293c6c1ff8306251572268e7205b4d173fab1fac2298ae43a241013aef623')),
}
PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG = 'cc608e0ecc282ac67f36a8faf7682a38092af8ddd82ee481736dd7328618d80f'
PRE_FITTED_POLYNOMIAL_INTEGRAL_MANIFESTS = {
    'function.accepted_polynomial_v1': '8787c28513db08a1b2f46ec235f0470e06d671817f3b835a9821f619397d6e9f',
    'function.finite_sum_v1': '29def4a77ee971d2feb5168be286946539cc9fda550cd6bb30770880aef118a1',
    'function.fourier_partial_sum_v1': '66ab66561e895c7cf1f98a4609b05c4ba25dfd47ed156f7d5342683e8996707d',
    'function.functional_series_v1': '5ed33f14884ce945a8448a944483bc3a306ea3a7976d1e614663770c4f8ba9da',
    'function.koren_static_6bx7_v1': '6d748963cabe3bf158b4928e794fded47b32b2fe0a2721e7a84bd4132b9adf7e',
    'function.laplace_rectangular_pulse_v1': '20f2690d026e4fa3166c312032e53e01587dbc14148b09ae51dc01a96f3ae46c',
    'function.physical_surface_v1': '451e49a2e40004914414bd2604cd512797842874e7b29b81ade7ba36823990ce',
    'function.piecewise_real_v1': '49978249c7b684a05ad804aa0c9b8afe9acd66b389eeb21a10e8415f2cafbd2b',
    'function.quantity_nested_polynomial_v1': 'd036f04de4382e4334710f18e78461ba60dc61b55472e4501b01e5093421d459',
    'function.quantity_pointwise_sum_v1': '2725d73b9bf28e30ef95e4d589757be81acba53362f49f10f9d0b74917e30ae6',
    'function.quantity_real_ast_v1': '441161e853b7e9df9f7aa5a21c3f61d020e9827b9d5953163c7843411a85e050',
    'function.scalar_real_ast_v1': 'a184008f448dbc2c36fe5c1b5c198089ce359a9ba67f7d640259d4866ff7fff6',
    'function.variational_quadratic_v1': '31eb09f092c8b0611f34af1552389a4314db7d7dcb4fb5ea8f7c50f5f03bf99b',
    'polynomial.scaled_binary64_v1': 'a365c8a4a50f3cacf9a16d504299967f1b3f6ff623302e3b57dba6e5376d1066',
    'thyratron.ge_2d21_formal_v1': 'a3489ba0cf1fecb9291138e877676e1218fa698075f0e2124a7984f1a16ac8e2',
}
PRE_FITTED_POLYNOMIAL_INTEGRAL_SELECTOR = (786885, '9042b4a9f573ee73d42bf6453ac95d99e67dbb1be1ab465ca5b32be109abe8bb')
FITTED_POLYNOMIAL_INTEGRAL_TRANSITIONS = {
    'core/python/gxtxt_accepted_polynomial_evaluation_v1.py': ((32805, '07888a69c3cc71bd75f677260492c602777f41af8bc1227c11290f51fbdf7335'), (39212, '48363e26ad896dd620475ee7ec924634944fecf92de9889777bc7fcec3384cac')),
    'core/script_bindings/mathematical_model_provider.py': ((36533, '4841df871b804128557d7212dd69cfc98706260e70831847d1902711b5015391'), (36626, '2e2dd78446d29d35a72384092bb9a775a52996a34eaafb5a41354cf7f24e698f')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((251603, '13ada0f59bb7928369cd6c4c4d0e0266164ab6c01e395d793c97405f0f64ddaa'), (255997, '2862b2f1ed65af6c82f7be65a70cb34eb5fcfc68da99e2b5b41ad7bd811b327b')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((926018, '3d7500f30e1eef11fd4f2899431c3716186328cd7fee68503d8c8fb275dfae14'), (930714, 'a02f7f5c2d30f98376984a54e35e53249ade463fe43f524f70fa4decd446b7bb')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13461, '27a293c6c1ff8306251572268e7205b4d173fab1fac2298ae43a241013aef623'), (13997, '487f894a00e0ab49d95710bb16c7a128c02fc7a9df97006d9134e462a0fcec0a')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13461, '27a293c6c1ff8306251572268e7205b4d173fab1fac2298ae43a241013aef623'), (13997, '487f894a00e0ab49d95710bb16c7a128c02fc7a9df97006d9134e462a0fcec0a')),
    'plugins/modules/viewer.mathematics_explorer/module.ini': ((23397, '625fe9384bc09bbec4f61fa1891ec70d200e235681252ee75febcabfefe3535c'), (23424, '560a1307a7b30111907a2c79a623d4a21626b015a7068ec03c9c2bbebbca503c')),
}
PRE_JOB_SETTINGS_READ_CATALOG = '049b6358dde9add869f3086cb4dbab1cc36819ae1edf511d62a61a25ecfc986e'
PRE_JOB_SETTINGS_READ_MANIFESTS = {
    'function.accepted_polynomial_v1': '43a56e8dae32dc0bf90c8a8e5b4061369abcbb5023ca645b12c410052a070875',
    'function.finite_sum_v1': 'd977759519236b0fea159a43f970b0232b61e343845566e548ef437c4ce4c2a3',
    'function.fourier_partial_sum_v1': 'b67025f8a6bf87ef1291582e4737af9be01953026532921f6629b47c4c7aacb6',
    'function.functional_series_v1': '0fb393197697fbff654dd4c692596c141fdc609886ea88cfdb83485d1bd90366',
    'function.koren_static_6bx7_v1': 'f08497b4315840e59d523b1e5b62c8b2a3e811c143c0013e641c46f0255c3970',
    'function.laplace_rectangular_pulse_v1': '4c33ea5844c672ff39e9e049d34a688ce2a3d1d41db0a8b37c4eb8e724f69de6',
    'function.physical_surface_v1': 'bea36a583d7fe7b8d8c8f3a9aeb454768267c475bb33e369a23372003770d540',
    'function.piecewise_real_v1': 'b05c4c3409371039b15a96028e564df562f76db21200c27bef89fbbc18331d3e',
    'function.quantity_nested_polynomial_v1': '5140eb0af42e1eba2e49ef06ea6848a473dde6c7a63214c61a3485f254651c45',
    'function.quantity_pointwise_sum_v1': '1ad0b1b8304469cf599e9949e5d87652f260c5c9b05fd02e56a06df20290cffe',
    'function.quantity_real_ast_v1': '289d5c05ce4bb0826b7d8386d4b7966ad18b95703c231c501a1f87a207b20af3',
    'function.scalar_real_ast_v1': 'c0e9d879e59bbdb89d428a2ea26107fe22c614c88e33c3346a89509d76ad1f01',
    'function.variational_quadratic_v1': '77a65e44e131b37c5ad3fae72083fa1c5a19eefaf95ec894d2290c157b7ee5f9',
    'polynomial.scaled_binary64_v1': '1efe9b09ff5bf80e302650abf9bf6ea05948b938b3807633d07eac3d055738b1',
    'thyratron.ge_2d21_formal_v1': 'ed8b45cd61fc01daae438eb46c971920421857f2f38b31392a05babe550247e2',
}
PRE_JOB_SETTINGS_READ_SELECTOR = (791870, '79333f49bf33c58570850cd67625937d4523fad45793e0e12680c8a010360941')
JOB_SETTINGS_READ_TRANSITIONS = {
    'core/python/gxtxt_job_supervisor.py': ((161693, '9050fb579ede530f4f5f543aeeb9862f4f56af79974d612e798ca445a1c3a0c2'), (161857, 'cf791c19cff583b06256b344d19a11bec6cd653281a59e10226b2ee1ca2c22d1')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((232381, '11973210c98764791a42416c5829eb5081338378d611ca212523684e2c50c46f'), (249020, 'f9f08d41b71950df35ba07f38eda596551fbb9416bd947be701d7d69baf202d8')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((694423, 'a4533f3544f5b2368cc271820d921292d5d6459fc1c323812a7d4f2faef7b1da'), (716045, '96d542374c3485cd0319f0b37028bd51cf1f04f8550186d5120f2a0205e912b2')),
}
PRE_RETAINED_FIT_SNAPSHOT_CATALOG = 'bb4179010c20a4697d64309d8c28a1fbc71c6c6605c63b2eb345a2cc05321605'
PRE_RETAINED_FIT_SNAPSHOT_MANIFESTS = {
    'function.accepted_polynomial_v1': '9dd1bbecab9d1c47a6e37c906523b9325ed152cf40776a9b9979a32cd0a22e60',
    'function.finite_sum_v1': '677de4fb93a6aa1a70a6705e7f7dcca448de1dfcfcbd8a008e74637ed29dd76b',
    'function.fourier_partial_sum_v1': '4d53d1c9a107ac617d34b6e7ad7a3957c70fb9dfc41efd6217a08093ba2fb541',
    'function.functional_series_v1': 'c51901649531d4ebcdf8cc03969f8dd1ea6e47ff3942b4aa2cdd478dd6ecaf36',
    'function.koren_static_6bx7_v1': '2480eccf383b56902f2e37bb637e19fdb295350e8ae6629f4389ed38ab5b99f7',
    'function.laplace_rectangular_pulse_v1': 'caa976fd95036b4ba82064342a74d8340cc13209994670c2f84e6a13a1e5deaa',
    'function.physical_surface_v1': '5c021a61f651f25aa1a4d254444c9878fecb146fcb8a794f8dad2e73631d9982',
    'function.piecewise_real_v1': '16a836c308e0c906136230975b9f96d10922717270dea48db9a3123e8d6187ae',
    'function.quantity_nested_polynomial_v1': '9526208c0d9616097ea54928fe0910e0eeb2dff28183e26739cb6ed2e2902c24',
    'function.quantity_pointwise_sum_v1': 'fe36c0c8ee2a5adc147e3e70f656d3fa228e3b3af496fa034a4eff518965692d',
    'function.quantity_real_ast_v1': '2e59e583f944b20dbced0fa7d23ace53d320a1a96a44c0ced573ca2c85cedd3a',
    'function.scalar_real_ast_v1': '318666ab4786e0ee292a1a3d828564a727ea7922e2761990b3c84949e6235c7c',
    'function.variational_quadratic_v1': 'b102d80adab11ab74cd746bd91f96f0d286373b1d9d93960823251c2e2b469ec',
    'polynomial.scaled_binary64_v1': '564bbb0c8519108bdfcbd877df567b3377a34daccc0adbdd12d403b29174580b',
    'thyratron.ge_2d21_formal_v1': '87900efc0bfaa0f238b4c3dc4e11c3e303af10d26d70bf1ff28ab071beaa6d19',
}
PRE_RETAINED_FIT_SNAPSHOT_SELECTOR = (795718, '43b1ba1872f09034854297ba186acc38f7600c7728ee3fba6c449f62d7b3f0f4')
RETAINED_FIT_SNAPSHOT_TRANSITIONS = {
    'plugins/modules/viewer.dataset_curve_fit/api/curve_fit_recipe_v1.tcl': ((23768, 'dbfbdca4c830552424d024a25ba3c26414527272aac99371f11bd104a47f30f4'), (23875, '590d4c62770f70f823b58d8f04bf237795e91ab8f5bcb6a5db7122d35dbed078')),
}
PRE_PIECEWISE_ADDITION_CATALOG = '4975fddfa509cec796901a1dff87c7d7706552fad586521f160d49b987ae20ee'
PRE_PIECEWISE_ADDITION_MANIFESTS = {
    'function.accepted_polynomial_v1': 'e2de3f59d082514ffc891f06c2d937f61966da538d2a9d2e8f5133977bdadb6f',
    'function.finite_sum_v1': '4f45894b58a11b52575d216fdb22802581aff36752435ae38155d9808f6f229c',
    'function.fourier_partial_sum_v1': '3a21a48ac794acfd09ac517503125c87157bf63556c0d9d85c49a63f26a3e239',
    'function.functional_series_v1': '590f0f96a8d5dc5ed36d30a322a0f464c76866565d36d9e987830e0e676478a0',
    'function.koren_static_6bx7_v1': '087ee8b8352a50539cf27734c400ed435aa69afe36061a8c52dac479eada7f48',
    'function.laplace_rectangular_pulse_v1': '1a4f34d84751ba54927f7560fbb25be6b75e4b60e6f2cccfa85f242f626306a8',
    'function.physical_surface_v1': 'ff8b4fd7759b535e3bb19a9a1d0bfc9dd5fd90c882566acd16b9b646e4e25443',
    'function.piecewise_real_v1': '6f6b2e58a42634e41bdf68ad72ab2e99cc222c361fdae5ca8e765118a52a1692',
    'function.quantity_nested_polynomial_v1': 'ad28a849a77321904ffd635e8b42351504bad7c5d796a47308455fca67508253',
    'function.quantity_pointwise_sum_v1': '1667ff3bb112a1904008196b65d9986a2315d34d16765bb320f3118e7f7c563d',
    'function.quantity_real_ast_v1': '95d15f64887045dadf945d14043b545b994bb372cd5d04b3f3b55d8dcfe0194d',
    'function.scalar_real_ast_v1': 'aab566d1c0efdb20d7d3df5d5f67301c33a04577d2f6c301faa517b55188a95f',
    'function.variational_quadratic_v1': '38e04042a1ddd6c189f9527b6fa75ed35a88be8c5f7008a9a343af5feaacde07',
    'polynomial.scaled_binary64_v1': 'e4f4ae7faa3d9bad64e02883c6a9d025a5baca1f2139ee602a4a14c2b2dd87f1',
    'thyratron.ge_2d21_formal_v1': 'a7ee307c18f1f174302781e27f04836c8144949edd4bc75ca80eeafec1502ca9',
}
PRE_PIECEWISE_ADDITION_SELECTOR = (799259, '98f623dba71c8858d4f43b8ffeca6e52fde5a0ddd4d6e4b8c6ef00e4547f127c')
PIECEWISE_ADDITION_TRANSITIONS = {
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((19370, '00e88e59e70a1b9cd25748442dcfa1447bcf5cee27971403d4dd5d1f87f8149c'), (19591, 'dd89c28ec938779eea92ada70e3c06e826ae9a6f2c6d789912294cdf7a3acacf')),
    'core/python/gxtxt_function_execution_v1.py': ((42032, 'c079a5c8c6341fe61f0ef655e245931fd7089ac28cdf3abc5f1b62dc9f63c4bf'), (42080, '80ca58d0752529e2b738a9851d2a1a20c56b2cf561ac85712f338c4059e86bdb')),
    'core/python/gxtxt_function_object_host_v1.py': ((50770, 'fb3d466ba641390987520ceb5c0413709f513b77e90f7b35c9f5f7360a6b6cd8'), (51641, 'd737dec52d43f9e30b6c4e27bc764d7b5d1f7ed05a238021d7070297ae799a3c')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13997, '487f894a00e0ab49d95710bb16c7a128c02fc7a9df97006d9134e462a0fcec0a'), (13997, 'cf2457d1299d83510dfe338450b8433c279660194b5ad323a78a86b82fe31847')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13997, '487f894a00e0ab49d95710bb16c7a128c02fc7a9df97006d9134e462a0fcec0a'), (13997, 'cf2457d1299d83510dfe338450b8433c279660194b5ad323a78a86b82fe31847')),
}
PRE_PIECEWISE_PRODUCT_SCALE_CATALOG = '80593f503413bcae5d68a35cbd8ba19c5412178e1ac427bf79cdba9b0d57ba55'
PRE_PIECEWISE_PRODUCT_SCALE_MANIFESTS = {
    'function.accepted_polynomial_v1': 'f2ec778e645bcbb9d1982786c4545859c3d68aa92082f735ea3bab4750df72dc',
    'function.finite_sum_v1': '83ef47ea670707ae2d905c40094e83827978a583c092a11796f5c0ccdd9099fc',
    'function.fourier_partial_sum_v1': '14162782b14d4a35566d56eb6dd53118587309054904d9d80db4aaf2503025ed',
    'function.functional_series_v1': '14a475ebe10fa481ab9a92d95ce949f99d2d09ca27fc160dd5be070ff1b4eb8e',
    'function.koren_static_6bx7_v1': '78362acb23fd7321dfd2c4193e65ed9b63502d01f81d3f20ab58e38caf7859d2',
    'function.laplace_rectangular_pulse_v1': '861e94150b4ef9d756276e4ca7b04645dcd4c4f810025e1da65f34ed36b3496c',
    'function.physical_surface_v1': 'ebdf3565a264a486fd1e44e661bf02ee6bed61cf8883d26357917b5eb75824f1',
    'function.piecewise_real_v1': '84ee7853001e6dd365df0bfaefe682657a9f6ce7d8037f78e30605f20adb8267',
    'function.quantity_nested_polynomial_v1': '0ac163e41cd139bdd8d6899bb6328e57fb12641c8bc7e4246efaae3fbb77179b',
    'function.quantity_pointwise_sum_v1': '701d12610e9ca46303474504d33805fa05967f45b934224aeedc5cec11ef337d',
    'function.quantity_real_ast_v1': '032631b49a911f5ecff0269bd59f9af8eb5f3bb39f37dc6d335669f0fe9a6c49',
    'function.scalar_real_ast_v1': '1357f1f12dc8ab30c30ba98f3bedd41cc169308c90db01bba81eb1242c577b33',
    'function.variational_quadratic_v1': '3c377dae7b3e17b2a71d0074575f4dcd2b08dab589c45df2e8a6e5c0d6dd7ab9',
    'polynomial.scaled_binary64_v1': '8f50a3f32a0962d6bac241359f3c957be5bd60e39abefc9ca166aa690455b657',
    'thyratron.ge_2d21_formal_v1': '24a4b44871a735d89832b6f49bd7eba5d3831dfc0ea1d478abdda58fecd6ebd0',
}
PRE_PIECEWISE_PRODUCT_SCALE_SELECTOR = (804264, '07d070b7ba9872a1b111959e64db6e84aab86ad9216c590ab4e3329a8ebb9cb1')
PIECEWISE_PRODUCT_SCALE_TRANSITIONS = {
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((19591, 'dd89c28ec938779eea92ada70e3c06e826ae9a6f2c6d789912294cdf7a3acacf'), (19792, '47f36e00bdb005b5be6e28f38e007b1ce7e39fed3e01c2155ab1ef0a10517232')),
    'core/python/gxtxt_function_execution_v1.py': ((42080, '80ca58d0752529e2b738a9851d2a1a20c56b2cf561ac85712f338c4059e86bdb'), (42138, '80948a627347b6bfb7c0bf0ee77dd8134d93aa095cebddb091be87398cbc9e13')),
    'core/python/gxtxt_function_object_host_v1.py': ((51641, 'd737dec52d43f9e30b6c4e27bc764d7b5d1f7ed05a238021d7070297ae799a3c'), (53089, '0f81207a336080e4c5213aad72c373c16952be153da684bef2a5ad7753f21b94')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((249020, 'f9f08d41b71950df35ba07f38eda596551fbb9416bd947be701d7d69baf202d8'), (249839, '1d3956e5c3276812f88747cc9e3797ca5203ead1ad4aae98f20ce4248480621c')),
    'core/python/gxtxt_script_inspection.py': ((55767, 'fcb28bb05f54c5e5b60956593e84e3f2148ccd1a369b239626ef559750b8435e'), (55938, '7fe8644c43af9cdd51d84edd66a2fe91bba65742b6190433b2b056310a5ab2f4')),
    'core/python/gxtxt_script_inspection.script_bridge_policy.json': ((15087, 'b424fd3e3303bf77d81266e34016fb566a4485ae465415c17ea08471d5c41ece'), (17435, 'c1621c82ed4dac4624424a84c54610e8ac9e7eac9abb8e51274534306f3a76b5')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((716045, '96d542374c3485cd0319f0b37028bd51cf1f04f8550186d5120f2a0205e912b2'), (717556, '2dd5bc65b8f728e36caf23e5b98889956612c5c48c97e0ce06504f5ed1010bcf')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((13997, 'cf2457d1299d83510dfe338450b8433c279660194b5ad323a78a86b82fe31847'), (14116, '1931b15df74408b77285fad4c8453bd1988d8250a750f13f7a06688f224e45d7')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((13997, 'cf2457d1299d83510dfe338450b8433c279660194b5ad323a78a86b82fe31847'), (14116, '1931b15df74408b77285fad4c8453bd1988d8250a750f13f7a06688f224e45d7')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.script_bridge_policy.json': ((110335, 'c816221f984f7a89ec3cda8f0685122d29698b6f21bb38a26c7e8133046d4315'), (129717, '3b1bb7d1b22f2eb1b6b55d26974b472abce1f41d998c25c0230e5360e75754fb')),
    'plugins/modules/viewer.mathematics_explorer/ui/mathematics_history_tk.tcl': ((14825, '6727a8aa7d76f2bd87f441ea74fa7707ccb09a8a95fbed2c96666c740890285b'), (15002, '8437d29218ca814f183950d096036e40f9a7c2fb299b0c5dc93f233fc084b622')),
}
PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG = '27d68b1cf249a7d49d425697a74122c4c4b6dd75fcf7db7556eddbc59fd506ae'
PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_MANIFESTS = {
    'function.accepted_polynomial_v1': '2d24b7226506b3f9b8ca0c998798e344469a9beecb702d67b6ba74ee9c549bad',
    'function.finite_sum_v1': 'f026caed061c4d2b83b5a71e808a4f633a13006e40ac4f827c42553afb4ce7e5',
    'function.fourier_partial_sum_v1': 'b3b281810c68381754a4bfb901ba21ddd3e5f36d9bebc13a3b6b64c0bc925ea4',
    'function.functional_series_v1': 'ce296bb808ac8ef5ddd6e10be517322602c46398b818bedbc760ccccb4c17bb0',
    'function.koren_static_6bx7_v1': '295a95e6f13eebee86b01399cf7784a29ecea4b8417441bf56693cc314fdaa8a',
    'function.laplace_rectangular_pulse_v1': '9833e1df9614aa88f900bb2764b132a53f042642c040e286b841387694501a69',
    'function.physical_surface_v1': '91d33980dd957776553c0d59f59cdb12f1258f8e08ac903483f0e230dde94a29',
    'function.piecewise_real_v1': '3c5cb452919cc6022cc8a1c5129122c44692fd02fb14a708a3fc63fc71beeef4',
    'function.quantity_nested_polynomial_v1': '3f034bbb7dabf7016f0e8cf111fd289d67b3858248f7a6d5690372715bb7308a',
    'function.quantity_pointwise_sum_v1': '50e84ef90a4ae49b48f46ee10a81a83182227bc93066961beb58eaa7dbc5b434',
    'function.quantity_real_ast_v1': '39504670b97eda48dd1053e465f464336c573f4035cd53e11159b7922d5c3e6a',
    'function.scalar_real_ast_v1': 'd8b3c14d0770a366a2f0cc97ce2950f092e073806cf5231953c0cd1bf2e01440',
    'function.variational_quadratic_v1': 'b5daa46598c9a15063de67c4faae3296321acf3b7becb0875b20ec074aa86235',
    'polynomial.scaled_binary64_v1': '05e546dece9569a7923725937490153bd45a1f34ca6ebc5eeb41b323c41c9542',
    'thyratron.ge_2d21_formal_v1': 'f762c55548dc4f766aa92143c2709a77e0fb97d68cb82ec094eea4156d110ea8',
}
PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_SELECTOR = (810820, '5ddf94ed9dbeca749accc67b742da2244b4ff061c0c6fcc38bb5ae792d250d37')
PIECEWISE_PRODUCT_DIAGNOSTIC_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((53089, '0f81207a336080e4c5213aad72c373c16952be153da684bef2a5ad7753f21b94'), (53562, 'aeeaaac94f59b5c208cff7366f0be031fa9cb20aec1c7d507cf22638fc157e5c')),
}
PRE_PIECEWISE_RESOURCE_STATUS_CATALOG = '27c36b0dc7d86f2f081d5dbf00a84142632fe308541bd041015ceabb88672764'
PRE_PIECEWISE_RESOURCE_STATUS_MANIFESTS = {
    'function.accepted_polynomial_v1': '0edd2f3d0202f3fdbfdcf33db90e67d49dcba34fdd3d9cf279dff943bf360a1a',
    'function.finite_sum_v1': 'e8f209713ab1c3bf76376356bc4850b745ffd605c8153579cda0904c2316ee97',
    'function.fourier_partial_sum_v1': 'd8310ed82dbe96c00a6b16be83e34cdb63a1481f5958a3a4efebbeef5c10c2e0',
    'function.functional_series_v1': '82c6eadfe8423ec08c1813a24706dec72709168aaba9133ae58ee95e3ca7deab',
    'function.koren_static_6bx7_v1': '64dd13ddddc864c4b8ccb51a49289e38a70e04ea6c0b216bca56f2fa298869c8',
    'function.laplace_rectangular_pulse_v1': 'bfa7617a0a7c031e56e71cd96ff0ef3f5189b6d71943bcee2778fd6c2c447666',
    'function.physical_surface_v1': '0c7425a2546a4e45c08c137c196f4c8226907c2b4b480a3321401544306eb2c7',
    'function.piecewise_real_v1': '2690643db0fb20a1c138936edf6767a2d9f9abb02379af148d98e63b50e96573',
    'function.quantity_nested_polynomial_v1': '1760575728af5faa42f8a855ba425f64a367a0062674d93691074cf5d9803b51',
    'function.quantity_pointwise_sum_v1': '9c462709fdf27d9359915bf2658f4aea17c4eb5392583a308777e0bb8e66afb2',
    'function.quantity_real_ast_v1': '8ebeff90a140709e1fbac6edea458c4472068d0441d9d4477d24be842ed66c4d',
    'function.scalar_real_ast_v1': '30a64d7ff724dd79290b2ab2988008340506e1c50dff63b761a0848ca210261d',
    'function.variational_quadratic_v1': 'bd6d764a397b1c137abf77056d14506471fd303192b630e776960896ff47ef72',
    'polynomial.scaled_binary64_v1': 'e4189350a5b242aa73e36117a5a366f01c30fe6fb52246f07abc1152a0f965c3',
    'thyratron.ge_2d21_formal_v1': '9594d65fec1a2b98216f29235f62aeac4b25e067bc51249fd34214c72645f099',
}
PRE_PIECEWISE_RESOURCE_STATUS_SELECTOR = (814519, 'a99c0d47c6fb6f00a3e80f4da87bb6dc498645e7b375725c72abd800ea12504b')
PIECEWISE_RESOURCE_STATUS_TRANSITIONS = {
    'core/python/viewer_bridge_control_v1.py': ((30491, '8965f5181bfc63817911af251ab12e503b97a6feafda8897aa32f6d6be8d7236'), (30987, 'dd79d22e476ea391801f09ff9d5ba477b2437fcfe2a75416beaa4a05a553c319')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((50536, '13a7d0ad43c2a4e673ed7cb1cc17d4e09af6cdbdfec951ef4092b4050a7aa55b'), (50770, 'f8260dc3f8a90b47eda3cddb0b61af6a091545d206cdcf846e747e0e8830c89c')),
    'core/tcl/script_execution_api_v1.script_bridge_policy.json': ((111640, 'd121351ac97753f9873ec223594126ee6dcb7a39904b274aa6f103bdfe3fa98d'), (122117, 'a120208ee122619063bd277e84162fce500ed62466ff52f6b1ee44a058f9ac02')),
    'core/tcl/script_execution_api_v1.tcl': ((56401, 'cd3ab8a3eb8f2dedba9915e2a224b5433c26e74b0129dc6035bad967681a88aa'), (56651, '04c6b3b7f76ab5c7ff90cee64a5348936ee84e92385d6b8c5ba54aac64c01565')),
    'core/tcl/script_library_host_v1.script_bridge_policy.json': ((49967, 'dc7f8ef91366f7b8c872df36f29dd4b305ab2ec8a26510987061ce8099342568'), (50449, '3b1a8817d9107c5477d986163d5262fcf947d83006440cae94bc4241d1cb7d21')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14116, '1931b15df74408b77285fad4c8453bd1988d8250a750f13f7a06688f224e45d7'), (14116, 'f156ffa2ab4fd7d34c1605a013da803737c1481db6eb6590a05d6d7ecb7097fa')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14116, '1931b15df74408b77285fad4c8453bd1988d8250a750f13f7a06688f224e45d7'), (14116, 'f156ffa2ab4fd7d34c1605a013da803737c1481db6eb6590a05d6d7ecb7097fa')),
}
PRE_ARTICLE_OPERAND_PROTECTED_CATALOG = '833d3f6be0baade4225c0fee0d58d28ede6d52685c528234097d8e5315ca3f83'
PRE_ARTICLE_OPERAND_PROTECTED_MANIFESTS = {
    'function.accepted_polynomial_v1': 'e8cca8c3c9e5339c2460d508bd5f6a05c9840156b9fe4326534ecafbd7773ae5',
    'function.finite_sum_v1': '08dee46417db2ba4e08b5c99e49cd9fe67e2edac20c15f5d930a5dca851fbca5',
    'function.fourier_partial_sum_v1': 'd2c07f0d7d3514c3b7ce24226d656586c63698e91f693f0aff7893c8382ba669',
    'function.functional_series_v1': '610d064c7c5d84dc988eeae582d7ac2bea7d6845de07c9167e927562d4a09ce3',
    'function.koren_static_6bx7_v1': '835f35b0ba80d30508129a8465e2a2160ffb0e41d1edd5214f997417f2cffe20',
    'function.laplace_rectangular_pulse_v1': 'ed067653ccf1c5818f1dba2b2d503d5119aa3a21ba0ea78e48bceffca8dc30b3',
    'function.physical_surface_v1': '3130f22cafe0e9040fdb4c9f0b8dbf986813d67ade51ce7903eab297d6e43825',
    'function.piecewise_real_v1': '7b51cb498b01672858ecf5699b357c6a088522b3c0ede6b92ce014e98a8f6d6b',
    'function.quantity_nested_polynomial_v1': '60a2969e6f84f7b9cd1b28882008a15d30409bcb361b0e54b7906370a135a91f',
    'function.quantity_pointwise_sum_v1': '92a898d05d6722d242703a8216455b5bf5347a78f6f9dd701f3f0aa863508047',
    'function.quantity_real_ast_v1': '1ba55887e6fc3ddf5854d82f190f4fe7c22265acc9e0dd2aa4f3710e6f33afd8',
    'function.scalar_real_ast_v1': '68effa58c2c8a1f8923799de3a845c5c07870b7c420611fe243b0f3f6b5adbbd',
    'function.variational_quadratic_v1': 'a2f2c62e28661de13bc1a30caaa906bde7f1bf1ecec9de69131ca634f3549480',
    'polynomial.scaled_binary64_v1': '5958f8a9004f87bdd3d7998929d71a46ac554359b83a2da29f0bf830ae55c8e0',
    'thyratron.ge_2d21_formal_v1': '309e64c202dca8e69dd4fab40df92c5cd0d1288e5fe497b14eaea64b822e93c6',
}
PRE_ARTICLE_OPERAND_PROTECTED_SELECTOR = (819425, '6c8a5c9bbc29a0af4aa45700b41e1bc5f934c6b00f0382e9667d228ddb636d7a')
ARTICLE_OPERAND_PROTECTED_TRANSITIONS = {
    'core/python/gxtxt_resource_manager.py': ((65492, 'eb6309a6246031207cb6dd10883f7a86486c1145b6702e2226561ba4eabd9990'), (66381, '36c7edbe11c40ac2fa048b7751ff19ee853f4d14b4d683b9de2a14c26eec7349')),
    'core/python/gxtxt_resource_manager.script_bridge_policy.json': ((45467, 'ab17f3446eff985dcfcadd25a32286fc284d8452e4b4785bd92bc4876528c137'), (52534, '0c3fd835fb08d1ae781a93a8c8da83f8ade3e4baaa866f1e783013ac20a45968')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14116, 'f156ffa2ab4fd7d34c1605a013da803737c1481db6eb6590a05d6d7ecb7097fa'), (14224, '2ee7b93966eba1e957a5896881f2138355f893307f7a3be93c8556e167d60176')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14116, 'f156ffa2ab4fd7d34c1605a013da803737c1481db6eb6590a05d6d7ecb7097fa'), (14224, '2ee7b93966eba1e957a5896881f2138355f893307f7a3be93c8556e167d60176')),
}
PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG = '7d7b45251289eb091708eb23f400b64442e3d4c92a6572ec17f0a83a046bd9c0'
PRE_FUNCTION_COPY_CATALOG_BOUND_MANIFESTS = {
    'function.accepted_polynomial_v1': '37eb06cdad74c5b18e1d4322735072b7bdec270d7e6f4bfddbe07b070c2a72b5',
    'function.finite_sum_v1': '490c19cc77719234195696e82087fda196211a01dacd68df583852f501f5da13',
    'function.fourier_partial_sum_v1': 'afe05ee6d531528d2545b03e0424ddecd80f0b8126e52cca3bafc697a81a506c',
    'function.functional_series_v1': 'b506a3e7bf7ef28334641df0814696090168ff22ed707d05052ba3a53ad44c68',
    'function.koren_static_6bx7_v1': '1b9a65444c0a8dd2aedfa3aec405ab9bb7848647a3c225d4c20843fb864c6265',
    'function.laplace_rectangular_pulse_v1': 'd1fa94f133c89978a549c8ac4dd17b31c7122ab1c38fe8b2511a8b6ab789cd41',
    'function.physical_surface_v1': 'b50d18b95cb7a15c03a2b18b4a216085d46625a835d42748f764237f6c276775',
    'function.piecewise_real_v1': '23d322a5af1a2b9ed68bacf9cdb3aa203db336722e62b8aaf6b4d8acdcbe1ebd',
    'function.quantity_nested_polynomial_v1': 'f11806444af8985f94058368f783c3d69e2183201041e5f896e8b83e1c763074',
    'function.quantity_pointwise_sum_v1': 'b3be31390fbd6fcc273f05c666a9e5609110d4a5e6ca93d99495da44c1d25347',
    'function.quantity_real_ast_v1': 'b1c2a33e7fecf61cc49fa553d609f4821911ae855dc03ffb9b13b7202d7ebced',
    'function.scalar_real_ast_v1': '9601edb2babf9df49920da66d9c198c70dea8749f7282edbc3cec16360fd9379',
    'function.variational_quadratic_v1': '416008806e863f38d92d2ff4e0b8482ab11621b21f8f739722eee85ef4151cf3',
    'polynomial.scaled_binary64_v1': 'b658d94647c6b7dbb71ae371dc54cfc2f6632c04d75371ffc30e2b7524ca621f',
    'thyratron.ge_2d21_formal_v1': 'ea60551cb5313aebbaf2c883684f2fc3167ba8888b8cee1671d3ff3a6cf11b33',
}
PRE_FUNCTION_COPY_CATALOG_BOUND_SELECTOR = (823703, '0b4a3b90838df9b26afc39c202ed5299ca53d03587534519da0751bfc8ecb5fe')
FUNCTION_COPY_CATALOG_BOUND_TRANSITIONS = {
    'core/mathematics/formal_chart_c03_layout_v1.py': ((9477, '9c09c47a77fd8d3f99616f955da496a41c8f01f01204c7fe744122b428ef1b12'), (9477, 'e441298976a422b09d5c2ee9e529e4d70b16619ced99590cb1957e5cec5a26ba')),
    'core/mathematics/nested_c03_layout_v1.py': ((5196, 'ba2735c142577c9a3174aa60ffcca3918e2ac813dd575a6ed5a7b147681f2257'), (5196, '7b84a821edd312142c3189fa9b05b7775d10ffaec81dd57d28d7df831086d010')),
    'core/mathematics/pointwise_c03_layout_v1.py': ((7017, '74c180d9e6420d51b6bc033d581f3687a2a20137b08bb4bb7fa33f1a56397ae1'), (7017, '2fb98128515c0de7b265ed0fc5149ac117cdd8def36d5a183b24378316f2da8a')),
    'core/python/gxtxt_function_execution_v1.py': ((42138, '80948a627347b6bfb7c0bf0ee77dd8134d93aa095cebddb091be87398cbc9e13'), (42138, 'd70a849ba390cb2e4b0e4c8d8d3e6865a12f3894e0a81c541b054e2c079a4ef3')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((24277, '61228749ed09ba4d4c7aa71463f00a382a46f07c4e30ed6171dc9d4e94feb1c7'), (24277, '0f7f5bfe3abe72c62b519cacd9d2fb72d6de5bf8dfd4201c2d19f7c315b1746e')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((32848, '482d18da6fe028df7f9c34a999be558e03635ba37e1665ed37603b566e52bba7'), (32887, 'f4bb0296bb814d014e8d8ea59eebf423cc60a88f2cb528bf93f4c23608e066ed')),
    'core/tcl/mathematical_function_viewer_v1.tcl': ((19231, 'ded12a829d960039dd893157832eee6432bc98138581f8adbda927588d1f62dc'), (23573, 'e733598e65303a6053f94ccceb10a2127ae40c20e7447954b45b9494714743ea')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((930714, 'a02f7f5c2d30f98376984a54e35e53249ade463fe43f524f70fa4decd446b7bb'), (979269, '381c0eb5341861814a60028fad25bbd7357c0542a5b8dc358b299c16046af3d7')),
    'core/tcl/mathematical_worker_v1.tcl': ((43867, '9cbaf24f3e3700f31cf15448b9b409213727bf817fa86a718cb8806956b46be8'), (44005, 'c450a215b72ceba7d071cfeb82ec920d03658f2d533ffd77c8910e12e7b52003')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14224, '2ee7b93966eba1e957a5896881f2138355f893307f7a3be93c8556e167d60176'), (14436, 'cb55008a6d60c3c1f8106344fede35b26f193f437ba22c3790e71e43f1892e51')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14224, '2ee7b93966eba1e957a5896881f2138355f893307f7a3be93c8556e167d60176'), (14436, 'cb55008a6d60c3c1f8106344fede35b26f193f437ba22c3790e71e43f1892e51')),
}
PRE_RELEASE_SCRIPT_CATALOG = '62aa6f82e72a4ab832f1b8736f908668b946ba057213b69653f669c79a69cec1'
PRE_RELEASE_SCRIPT_MANIFESTS = {
    'function.accepted_polynomial_v1': '7ec3008de3b2c5ca45d693088a0bd8477933fba978dbc3a6b23beadbb3d709d2',
    'function.finite_sum_v1': '51b5a97f3b9efe7cccd6335a832447ec9ab19dc4f4cd7e1730a5fa874d9035d3',
    'function.fourier_partial_sum_v1': '6939075b089b7c05817e579a0ac6eee88eed3af525e4da2ade69497ae2f3af1c',
    'function.functional_series_v1': '84189ffeb010af3c5f8c6b3eabdc2518cb84a57b1f3280cb762fe110624fd776',
    'function.koren_static_6bx7_v1': '22e4f283af5422b35eed356034959fc4b9d434f921b76034732b84234de9edfb',
    'function.laplace_rectangular_pulse_v1': '491105c58dfda92b0ee077e0594b02e954008834c393445b36c3c2f53ae60c46',
    'function.physical_surface_v1': '4c2a733152165ed8684998f086e6979a9a69bf8c0c1725331fa2bc9eb4e78fcf',
    'function.piecewise_real_v1': '64824073bb0375663f60d543c689dd5fc71eb7de7ae7f88e04abc171ea81a8b8',
    'function.quantity_nested_polynomial_v1': '3b10ac451aeafc7685af3b7ec05675c4a0183bbcbe24caa08c7a84bef002e168',
    'function.quantity_pointwise_sum_v1': 'e2cd44d657907bc31f28416b04959f08a41efd4062ad091c5d2c071986c59f40',
    'function.quantity_real_ast_v1': '7876d86b58fc913fc352549a2df703efbaea67fb0e021096d516f05abec84502',
    'function.scalar_real_ast_v1': '94624aa9dda4dc1f46f3d176c95267375047a85c6adf04cda96083addf3aa79d',
    'function.variational_quadratic_v1': '32dbc1f8c01627b50d4cc71aa1f2d4dc2702a92cc3b739eec94a6e6288a13849',
    'polynomial.scaled_binary64_v1': 'bcb065db804a1c50d15e7f37f067527e2bb68d15f0d9a158dbbb8b83b0f4034a',
    'thyratron.ge_2d21_formal_v1': '70cd71521eef65d336da00edeb7bc5b1701c1362344e880a22a8f5e702415819',
}
PRE_RELEASE_SCRIPT_SELECTOR = (829515, 'f43fa6a54637120e0e9e043124ffed32e89a8486201dd8ae00f329397002396e')
RELEASE_SCRIPT_TRANSITIONS = {
    'core/tcl/resource_management_api_v1.script_bridge_policy.json': ((302673, '79e8b4e2baa8f4cda1ac620cfc3767d45c4c0b9c4383f058dbbffea6f2fe3dcc'), (337082, '34cb87e6fa297a950b3c8d5f26e3e0da02786b8639f8a0e7502a87fd109ad1a4')),
    'core/tcl/resource_management_api_v1.tcl': ((34594, '7e1f4ec0b0fa9f28040b70760c48f39ab618d0d005ce08b03dda794ac5ef69f0'), (34594, 'b4a448b6775fbe6e55f316a940f77f459f53ddd66ff4ba70c987fffa285f4aec')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((290668, 'e4d47eaf4efa39695146f886272f25deb86b0a5c3d82bef8a2991b3c368c0c63'), (297589, '5db9321f55973dcb942daa3667eb730f106d322231985153a8813981bb7f7790')),
}
PRE_RETAINED_FITTER_PCHIP_CATALOG = '7216ea74241f35944f4a043e6de412f043416501850c6faf5c8951143d1d1edc'
PRE_RETAINED_FITTER_PCHIP_MANIFESTS = {
    'function.accepted_polynomial_v1': 'a79c2cb4ce30a9e62f9dce6d8754323e2d2780ae11978718a51a6070d9f39f39',
    'function.finite_sum_v1': '756693b20f07a8962527142fdf46662457d62802900c7d5fb44314d9e73db5bc',
    'function.fourier_partial_sum_v1': '97440e1f0bdc50eb60b8d02165fa51b459d398e7f86fa289a8fa9699a929e455',
    'function.functional_series_v1': '0988bf6fb2752f84360706e4d480914bc9db8a81dc8a309eeb30df760151e14e',
    'function.koren_static_6bx7_v1': '3a2d8374b948de9fe0eabb30d3ed849ec687aa9ed26a4929b8da130c803ee934',
    'function.laplace_rectangular_pulse_v1': '6cc42eacc95fbe5c26b55cd12e16ac60ed7102749d63c932053d29e87adf8138',
    'function.physical_surface_v1': '6169a763c78f67aad37847afd5f8d9e5d648b617b36b47e4ec36263159b62bf8',
    'function.piecewise_real_v1': '2ea8c15d2fa73d3501b2dd4a2c24cd7a30e6de3a66d6edd7cdbfacbe7a984b37',
    'function.quantity_nested_polynomial_v1': '8719582b75ab0223a7a14904f66b80057c004c5eb561dfba43067196b400a92e',
    'function.quantity_pointwise_sum_v1': '33bc1887d743e1691eda7cfeee3257d2afe4c6fbffc6cc20569e6ae69a765925',
    'function.quantity_real_ast_v1': '061e17163b85b1c5de26c2dc1ea960d67fd8b2220d1407fa615133cb9ea26300',
    'function.scalar_real_ast_v1': '5d3f88a5bcde368995a9fb443841bb7a21f6f7ef6c479e42a21ec740db06162e',
    'function.variational_quadratic_v1': '861188b310b4c265fddc6c73b144a726b16f55d5b408caf71883897bc08ee7f0',
    'polynomial.scaled_binary64_v1': '0c3ca0bf9ac6cc7d14424731a871dc8992a9c7a52ee0b19e8953cecb90471049',
    'thyratron.ge_2d21_formal_v1': '78a895ae00ef4156b170b3fecdbb4759b4af00c9d45629752627cce1144fd4db',
}
PRE_RETAINED_FITTER_PCHIP_SELECTOR = (833318, '585b70377cac15f6bf1f5f9270cb11cc76a9cb29ce1e87dbd09b1a86206d9aee')
RETAINED_FITTER_PCHIP_TRANSITIONS = {
    'core/python/gxtxt_accepted_polynomial_evaluation_v1.py': ((39212, '48363e26ad896dd620475ee7ec924634944fecf92de9889777bc7fcec3384cac'), (39726, 'fbde884172ac48a89828f1b85e551ceef133d7547bd836e7720ebf063bf3a8f8')),
    'core/python/gxtxt_accepted_polynomial_host_v1.py': ((10653, 'a98274477a2044af929d27ee501a497fe7728b3d76c411213c874a2bc3319c65'), (11821, '2be82873b2f9ee9ca9e627b0d48ba35aa1d29a6967f7a94f70a71ef2e163b84c')),
    'core/python/gxtxt_algebra_samples_v1.py': ((26967, '6e2a35bb6ddd275fb222a30c70843e5b53988c603460325d871f8157176c0d7d'), (26999, 'b135470de20b06e0d31feaae1a8a1fedb1ff11faf189930e7582caeda645682b')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((19792, '47f36e00bdb005b5be6e28f38e007b1ce7e39fed3e01c2155ab1ef0a10517232'), (19963, '3c3bf70cc20673895c075c2279dcf2e22d8bfa45f536221b5d2e97c7f6b4f31e')),
    'core/python/gxtxt_function_execution_v1.py': ((42138, 'd70a849ba390cb2e4b0e4c8d8d3e6865a12f3894e0a81c541b054e2c079a4ef3'), (42360, '16005d4fae3e0d953bf9448e301998cb833660456f80d450972da87066cb3e1a')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((13751, '726a64ba8fad2fe9f8009874271e7fa2dd5bb8641b918ce521c37e7de0421bfc'), (14761, '544f8391b8de618fe654280e7f528728ef558a436db3f4ed83a31e76b858dc9f')),
    'core/python/gxtxt_function_object_host_v1.py': ((53562, 'aeeaaac94f59b5c208cff7366f0be031fa9cb20aec1c7d507cf22638fc157e5c'), (53810, '430f89980903e2fc66466c10e38d0fd724fd37818747755a2bdc24176de03471')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((47472, 'c5ecbf37c7f70d8c25ec18967984158702d7daeaae46ad8efa8488bda4f4738c'), (47502, '3c8b5829cef804c7f304dc96effcb2f4db896c426ccec603076e4170004581cb')),
    'core/tcl/mathematical_canvas_v1.tcl': ((42549, '229742604c48094285de2d26d6acb016e38aaaf8bffb3527590eeb81b753e678'), (42728, 'f6f0396b11d46e0564c02597f8b87c7ae942e0258625cb006dc53977b377ed31')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((255997, '2862b2f1ed65af6c82f7be65a70cb34eb5fcfc68da99e2b5b41ad7bd811b327b'), (283939, 'b5f1a647a19158b0c4c7d57041114ab694579edc007edd8588623e1bd68f2d7c')),
    'core/tcl/mathematical_function_object_v1.tcl': ((31317, 'e6102cf72036db4a4275b69a6107285594d40dfef19b5fc731e1ab08a78badd2'), (31568, 'c0ba174adca4b2951f4193763aab3e40e162afbe885cc31bf1e6f2adcc5987f8')),
    'plugins/modules/viewer.dataset_curve_fit/api/curve_fit_function_handoff_v1.tcl': ((16258, 'acadf88ac4e484bdcfea3cc1c75ada58e8c99036c1fa9940293e476946a9348b'), (18771, '3e0cea9fd7d88d6a5b92324bfceb8d0cfaf83f8d980d894cb419c89c804aa0f1')),
}
PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG = '38792ebd85beef65af25960c36637f8a5449798d7219cdb25b8efc2807688c81'
PRE_RETAINED_FITTER_PAIR_EXTREMA_MANIFESTS = {
    'function.accepted_pchip_v1': '648bab71616772983e70b00c7594d8cc0ee7c056749f93ab672db768aa1c1361',
    'function.accepted_polynomial_v1': '1faed1879102dbccc0e93f06f0d7de283fe3494b480ace24bfcf1b97ed7f39d0',
    'function.finite_sum_v1': 'f83e0b65d3384bfda9c17bc3931f356b0f953a99f484589f676079537fe0c24a',
    'function.fourier_partial_sum_v1': '75f6f1d12765f7b77ae52f5e4d06cc27fbba1a344b453802f0221926f1fef535',
    'function.functional_series_v1': 'beae1135e777c43de176f1483d76a07982fa1f7aa9e099e0cdb26d64616521f8',
    'function.koren_static_6bx7_v1': '451de16d6061e9025855dc26e3f2ad562da1528f333ab2690a5d6877c70be41e',
    'function.laplace_rectangular_pulse_v1': '36c24f2ddc647e3b816675eea18343eeab48f3b0875bab11521a57c81c9d5b2f',
    'function.physical_surface_v1': '6d0a7b1d8f561d73faa4fba2997856f0f8e80727e62fa5a06f46012a1b2dbbac',
    'function.piecewise_real_v1': 'a7b7dadab476f2821b16f87d7cf82bcaa2d2810def9d4696d701736de3c7c8e2',
    'function.quantity_nested_polynomial_v1': '758833ec3dc11e13e2bfc1d7345dbcf817b5593ad10f077c346831f4ea58a93a',
    'function.quantity_pointwise_sum_v1': '4fa04304aaf5cdd7102af4fb9a4be73f3277f1d742593011623aadf5fcdad2b3',
    'function.quantity_real_ast_v1': '9bff8022281182a55d3da14a1e0f735756e275eefc070e081dcc155ca0622cdd',
    'function.scalar_real_ast_v1': '52a430c675a18fdd46a30d35ab55506da725209ccac14556c5f9380157c84710',
    'function.variational_quadratic_v1': '65be2a720eba88c3170e19f271df8468572b7d7740a7f34ba21506765b3a96db',
    'polynomial.scaled_binary64_v1': 'b434022c33ed97d480f4e4dafbb030c78425bf7403eaf2343991f8d76eb1f9f2',
    'thyratron.ge_2d21_formal_v1': '595f758cfc4352fa6465be8735026aa47cc31cb890c09403c06b9d1f72523470',
}
PRE_RETAINED_FITTER_PAIR_EXTREMA_SELECTOR = (839633, 'd36d69f7c7a61f6de718fd17dab38dde2cf9ec9ba76b82f57285020ffb7bb4da')
RETAINED_FITTER_PAIR_EXTREMA_TRANSITIONS = {
    'core/mathematics/piecewise_function_source_v1.py': ((9972, 'ac48e76dc0778a0c3009ad4158024633567a6c3ff93dc47c8622777c2c2181f1'), (11498, '3b33caeb7d7a3767dab8f8a405ef4665851abe0e3c28e633c26649c8958cf63a')),
    'core/mathematics/piecewise_program_v1.py': ((7059, '712196d071a721396289e992228880621ae7d54a2198d91822ff42aeb2c59d76'), (7200, '5dfd7879fca42b581815561b7126e15f3f8a03d7218bd7b49686976f446863df')),
    'core/python/gxtxt_accepted_polynomial_evaluation_v1.py': ((39726, 'fbde884172ac48a89828f1b85e551ceef133d7547bd836e7720ebf063bf3a8f8'), (40010, '598315830fe5af28c79e71b00a663af2f7a31223b1c7d0fca6677fea4bbe3a08')),
    'core/python/gxtxt_accepted_polynomial_host_v1.py': ((11821, '2be82873b2f9ee9ca9e627b0d48ba35aa1d29a6967f7a94f70a71ef2e163b84c'), (13213, 'dc968c2935754a9597961b09936da5746156bfb711b9025f8a518bc6b96ba73b')),
    'core/python/gxtxt_algebra_samples_v1.py': ((26999, 'b135470de20b06e0d31feaae1a8a1fedb1ff11faf189930e7582caeda645682b'), (27035, '650c51492290a527d99bc7e196eb479dfce5d105e36033bde3b3a06b0a06cf26')),
    'core/python/gxtxt_core_mathematical_algebra_service.py': ((19963, '3c3bf70cc20673895c075c2279dcf2e22d8bfa45f536221b5d2e97c7f6b4f31e'), (20122, 'fe75c217b2e5aa4236fb739ae78d0751e83a4393463224520964cec156927b04')),
    'core/python/gxtxt_function_execution_v1.py': ((42360, '16005d4fae3e0d953bf9448e301998cb833660456f80d450972da87066cb3e1a'), (42832, '9f5ae956e7c9a7efc30145f6658411835f0829cdca43cc7535f1e2dba823bcee')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((14761, '544f8391b8de618fe654280e7f528728ef558a436db3f4ed83a31e76b858dc9f'), (15967, 'ff63c7c6bcf42477e372d38aec62c6ef780c8b6fe4bc7e20eaff24face9ad992')),
    'core/python/gxtxt_function_object_host_v1.py': ((53810, '430f89980903e2fc66466c10e38d0fd724fd37818747755a2bdc24176de03471'), (54866, '689e37b43e92613b903ebd62b262f90d5184bbde2777b5d3fd8d82ab59541430')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((32887, 'f4bb0296bb814d014e8d8ea59eebf423cc60a88f2cb528bf93f4c23608e066ed'), (33189, 'e66b04b542111404ab7096ce6867478711187fb5b869b741851c658d2963250a')),
    'core/python/gxtxt_retained_model_execution_v1.py': ((47502, '3c8b5829cef804c7f304dc96effcb2f4db896c426ccec603076e4170004581cb'), (47531, '5c872710209b66a66d5781536742990ea4241880935c3fbbcc1fdce4d46bc388')),
    'core/tcl/mathematical_canvas_v1.tcl': ((42728, 'f6f0396b11d46e0564c02597f8b87c7ae942e0258625cb006dc53977b377ed31'), (42959, '6fe8a526f32030b3f8440c15de0272f119cdd05d33cf1e1e81e6e2ab89425981')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((283939, 'b5f1a647a19158b0c4c7d57041114ab694579edc007edd8588623e1bd68f2d7c'), (312569, '03dcd4120e7dbf7b56e800e20d871e0086b523e4f8e7123bd6d6ead6c8b5caf3')),
    'core/tcl/mathematical_function_object_v1.tcl': ((31568, 'c0ba174adca4b2951f4193763aab3e40e162afbe885cc31bf1e6f2adcc5987f8'), (31893, 'dc84b8382ae926da6992634405480fac08437b107c277230c140974166c7fe54')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((979269, '381c0eb5341861814a60028fad25bbd7357c0542a5b8dc358b299c16046af3d7'), (1028708, '4fb23be7c42241e80ec789d93914a0df1eed2b6d930d53d7b880161b4a059b1f')),
    'core/tcl/mathematical_worker_v1.tcl': ((44005, 'c450a215b72ceba7d071cfeb82ec920d03658f2d533ffd77c8910e12e7b52003'), (44580, 'e4947940d6a2474330745834371e46a17dc9e1305b432d2e020591a89661d70c')),
    'plugins/modules/viewer.dataset_curve_fit/api/curve_fit_function_handoff_v1.tcl': ((18771, '3e0cea9fd7d88d6a5b92324bfceb8d0cfaf83f8d980d894cb419c89c804aa0f1'), (24991, 'df11f863ad6dac97656e84f34dd0a7881c5aae656d6e8bed657fe1f5dfbe8ec5')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14436, 'cb55008a6d60c3c1f8106344fede35b26f193f437ba22c3790e71e43f1892e51'), (14436, 'c588f4ebb7fed026600db0cab96ddc3c446772e8fc841ec225b1ce96610ff867')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14436, 'cb55008a6d60c3c1f8106344fede35b26f193f437ba22c3790e71e43f1892e51'), (14436, 'c588f4ebb7fed026600db0cab96ddc3c446772e8fc841ec225b1ce96610ff867')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((59940, '110afb77961c86528093e94dc9953718dbf3f681b5dbf799dd832d46b6c7839f'), (63945, 'b95a87fcec844550a91de1988762b14a3d28c0e407a2cb76f1708ba91838b2af')),
}
PRE_EXTREMA_RUNTIME_CATALOG = '64f67e20ef3f71104e7cb7eadb4c0bae3ece87d5cc7f4607766536d11c82eb6d'
PRE_EXTREMA_RUNTIME_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '4fe146679333abf0f9dc57997b76d052d9d4558590bdf5f4f35ce977d1c471d0',
    'function.accepted_exponential_v1': '40dc65cbe5b72b0840d2a1d85a6d6e3eb88c9f0f9478c309baf1c827ba2ca77f',
    'function.accepted_pchip_v1': 'f6aff89af3a14257631abbb6992b2c81e16968c9352c9df484ce8ad0053cdaac',
    'function.accepted_polynomial_v1': 'aedfb7483dceaa922a3510bbe643a7b92186e984e4e6bbcd0334a1303f042476',
    'function.finite_sum_v1': '79d5eee05821894b32b2a824f187e2799519e78105e55fd63b0f0e10b8347fcb',
    'function.fourier_partial_sum_v1': '40a3e2af16e03637a68de1628af7f2b301db0b412f07df7b4ac050cd7467b611',
    'function.functional_series_v1': '1ce068a25b6ae738d71752b5655a1de9d3982120cc085702fdc490f81d5c0a5f',
    'function.koren_static_6bx7_v1': 'a846ba320db2ec9c9fb2e51c09b65d0dc8970b29ecf0769718082b9b01e3db6f',
    'function.laplace_rectangular_pulse_v1': 'eed887deb6e98e347e014ea5ddbf335d5892320c942960cccea4de6952495833',
    'function.physical_surface_v1': '39e3ac55fe9fd0c24edaa47e66095d8348d285ea643e56a53140b97468032956',
    'function.piecewise_real_v1': '475f8297628c5f6a4b82ada9a6942887e7f97073e1fd97e8bd436b38851a9c91',
    'function.quantity_nested_polynomial_v1': 'c439311357967a6f0debf05c3a7df7922c67369ddb2c45d5d7cce4d62a0f97c8',
    'function.quantity_pointwise_sum_v1': '01d75ed390562982c3982673c29beaf665d08f1f8d1cacb6bdf957fbfd277a50',
    'function.quantity_real_ast_v1': 'b76da8e06d08647f0263d5936bf7f6e2e4347f75da8e77b0a0b94bde1a82b965',
    'function.scalar_real_ast_v1': '790d4caba17c37b9ecc28cf8800a83909a79282b900473e433dd63838160d620',
    'function.variational_quadratic_v1': '5297defcc0738b329e8fb9633c1f78170fc50bb8f731ba669d9c7b57bc8b797f',
    'polynomial.scaled_binary64_v1': '39bcf5e47b275696862a22411b4f2b933ee4dbe9964cc33609817eb0d46d923a',
    'thyratron.ge_2d21_formal_v1': '85580c73ab29aa7709fe768abac6fe56eaa2918cffd4db3afe762f4e1749f346',
}
PRE_EXTREMA_RUNTIME_SELECTOR = (851329, 'da66f700fdd4b49f7be710fb74fee51e01f32e95751386f0d7aa24230f12a9c6')
EXTREMA_RUNTIME_TRANSITIONS = {
    'core/python/gxtxt_function_execution_v1.py': ((42832, '9f5ae956e7c9a7efc30145f6658411835f0829cdca43cc7535f1e2dba823bcee'), (42866, '39582d35329da3c6c4e24f321712bf4bc38ffefc6444b6c1da3a7da87611cb2d')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14436, 'c588f4ebb7fed026600db0cab96ddc3c446772e8fc841ec225b1ce96610ff867'), (14436, '5e44226df906d3fcc54d7b066dd90fbdf1f2055cdf2225968f3b76c43a070525')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14436, 'c588f4ebb7fed026600db0cab96ddc3c446772e8fc841ec225b1ce96610ff867'), (14436, '5e44226df906d3fcc54d7b066dd90fbdf1f2055cdf2225968f3b76c43a070525')),
}
PRE_EXTREMA_LIFETIME_GRAPH_CATALOG = '5a25a78b159aae612f6d9f2df91fc192b039079ad14273409e580aa2aa0942d7'
PRE_EXTREMA_LIFETIME_GRAPH_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': 'd2551f4845b0232f5da0239da02a277b30ab6d1d5af0e59056fb0d32b914804a',
    'function.accepted_exponential_v1': '1fb56aa2913e1bae2bfbf2393bc784289a35b5af0dc3afe0f4893909e87aa8d5',
    'function.accepted_pchip_v1': '22f010369064b690fb94fd9cbaf926b4d09e1db940da4390738dd7c74e0a07c4',
    'function.accepted_polynomial_v1': 'bb245dce19ca7f6bd6cc40399fa683e550f426b4c0133c855d42185be5e4584d',
    'function.finite_sum_v1': '60e8588bc55c826c67c2b36671c9a0c3306ee0980d239ead31d8fc370625c056',
    'function.fourier_partial_sum_v1': 'e3206352f8d6b445002c2fcc52751ff78908d2f08ba8aa277e1b007b7008ddf3',
    'function.functional_series_v1': 'f16f49499966dbaad3b9a84b2958117ebf462a792a3bd9effd2cef8bbbe0fe95',
    'function.koren_static_6bx7_v1': '2242a8e2ab5f8b8631ca9ba9f8c4b5edf0bbb625299f92f0ae90e2c6a5077274',
    'function.laplace_rectangular_pulse_v1': '682afd224bae0fb50a9029a67a36e1a3e9cfdd041d99bd6955fecb9373195b9d',
    'function.physical_surface_v1': 'bbc724d36d2ac555369dd4552e127e88195a7c4a5b9f998afc99c1dc9f4dfb74',
    'function.piecewise_real_v1': 'fae5a3386c4787e7c6f1d63f7bc9f36a7f2270c848c8fde019a3698b17c985fa',
    'function.quantity_nested_polynomial_v1': '61f581899b0b6509acc284a85730475cd93f93d5fb27d4e035bdba6e21c05c7c',
    'function.quantity_pointwise_sum_v1': '70c5bc6f16154538debfc2fa22dcadac3d83ae2c3e2c8540cc2f8eb70e9ddd01',
    'function.quantity_real_ast_v1': 'ac5820bcaa22aae6078a2ed451c0d0e12fcb5d5f4741942eddd2495d7fc30bab',
    'function.scalar_real_ast_v1': '197df39f0eb7d42f4f31a80adf258be2147f28d3a8e0fb4bc0dcf039832a00b3',
    'function.variational_quadratic_v1': '7e6d6d8d79085c62ba37870369ae76c7e5ed84aa65e4ccd7f656729ed080da63',
    'polynomial.scaled_binary64_v1': '7561bfe7baae3a97ad78df3e55fa57623bc51f5b8202b8f7630e4f2ade07862a',
    'thyratron.ge_2d21_formal_v1': 'd1496bef028ac2f69e63e48cced633c77292132be76f983d28ccf7786199c350',
}
PRE_EXTREMA_LIFETIME_GRAPH_SELECTOR = (855614, 'ba0a58899fdd2672e0e8d08eb1a2bf0b5da2cc99c7256aa0558754c39717c3f3')
EXTREMA_LIFETIME_GRAPH_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14436, '5e44226df906d3fcc54d7b066dd90fbdf1f2055cdf2225968f3b76c43a070525'), (14436, 'f1606d1ab4d6fd1992db60e9bb36ec7c33cd541d292c82e40d23fb6056f34dd8')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14436, '5e44226df906d3fcc54d7b066dd90fbdf1f2055cdf2225968f3b76c43a070525'), (14436, 'f1606d1ab4d6fd1992db60e9bb36ec7c33cd541d292c82e40d23fb6056f34dd8')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((63945, 'b95a87fcec844550a91de1988762b14a3d28c0e407a2cb76f1708ba91838b2af'), (64039, '88aaab39012b934095b4af883816f257adebb8c1a6a47843e8d853c1e022e3d3')),
}
PRE_EXTREMA_SINGLE_ADMISSION_CATALOG = '7e9a8dbf0456386011bd6b1149f2b860742592a300307a26f6a34eb8f48f8e9c'
PRE_EXTREMA_SINGLE_ADMISSION_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '1a0bd7f31500ef3d744366b5a28cf9e2f125a1bd674326b87f72acb4a8bef062',
    'function.accepted_exponential_v1': '14ad207c8ea64b27639d83c661dfdd240db72706a95d46780dfc9f6ab3f46b2b',
    'function.accepted_pchip_v1': '59b8f11dcb4e2e909f0aeb66bd810353d951eada9a3030a703fba7af0d4cd0eb',
    'function.accepted_polynomial_v1': '3f3be103a901baef3d6adf9bde3a864d619de106416c4d116870669e68f2deb5',
    'function.finite_sum_v1': 'de22692e90ed89e5d5c64ea5905b2481d4b1c8bfeede2e322bbe95eb9f437d6b',
    'function.fourier_partial_sum_v1': '7c69a46ab8d551fedc2e405583bd70a852cbdabecbb104b5ffd88c04d95b7091',
    'function.functional_series_v1': 'e76a711baeadc8781561beeb65c8a74c06c5f7b0ee5f45be2b912fc6b8dcf016',
    'function.koren_static_6bx7_v1': '0b91501375aca471beef40819b8603bb4e2cc41a7d43c0ad465111e2f012cfc8',
    'function.laplace_rectangular_pulse_v1': 'f8b1063f2e3da2a100a04446c3caa8916b78551ab688cb5cca8b7c7f50e42c5c',
    'function.physical_surface_v1': 'c11621dbe86926c1b33dab4c83cd79ec3f57017a5658603a6ba8191994f06cd2',
    'function.piecewise_real_v1': 'c44bf54bbd40f16f2fb8bea196db1cfc439e3001dddcd6ce67130b516204c795',
    'function.quantity_nested_polynomial_v1': 'ac01f613fafd53f0bdb696a59c47140e3558bd476dfcbea84eac323c316159a1',
    'function.quantity_pointwise_sum_v1': 'e840d83e0ac0a8b818c7910282498ec94e535bb967cae2c5501e37d554bd478d',
    'function.quantity_real_ast_v1': '46a99391170f9a31d1b3b3358c541f1e1305e56d1dd586f638620c8a5112444a',
    'function.scalar_real_ast_v1': '1996edce2a68d492b6899a47d6e4159ab048477f46a00c9834b03cd438ff9067',
    'function.variational_quadratic_v1': '8ac9cc9863a8cec2f93093e21eb4636c5e6b28d1fb01f339eafbd14187fc47a0',
    'polynomial.scaled_binary64_v1': 'b286dda3dead27c7785c21760cf02008307a94b86411a45366f30c417e9844a5',
    'thyratron.ge_2d21_formal_v1': '405f50f826b5b344001dcf16e5c8cb31e5b88bd2851b912827a979c88fa1c812',
}
PRE_EXTREMA_SINGLE_ADMISSION_SELECTOR = (860025, '9f526f6979069814ff55cb7a1981a2b3d01d559136e92c0282063ec8a5ad9e54')
EXTREMA_SINGLE_ADMISSION_TRANSITIONS = {
    'core/python/gxtxt_function_object_host_v1.py': ((54866, '689e37b43e92613b903ebd62b262f90d5184bbde2777b5d3fd8d82ab59541430'), (55395, '7eb6d788a5466e883a2cde21d6c5817f74be97fff1cea25f0b7bd1408d7abb4e')),
    'core/python/gxtxt_piecewise_extrema_v1.py': ((11443, '76ef1bbfd15056041974c9b940e8a69dcb21e82260cd343aa9c321a7e5f0a046'), (11525, 'cce45a43ba56c112a0d0423e35daa1e32d624714a414ca314a4f199c9b7ab259')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14436, 'f1606d1ab4d6fd1992db60e9bb36ec7c33cd541d292c82e40d23fb6056f34dd8'), (14436, 'd9de20c2b47ac93a579ceed2f284ff69bccf9af81044ccc1910b98559e506885')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14436, 'f1606d1ab4d6fd1992db60e9bb36ec7c33cd541d292c82e40d23fb6056f34dd8'), (14436, 'd9de20c2b47ac93a579ceed2f284ff69bccf9af81044ccc1910b98559e506885')),
    'plugins/modules/viewer.mathematics_explorer/api/script_bridge_binding.py': ((64039, '88aaab39012b934095b4af883816f257adebb8c1a6a47843e8d853c1e022e3d3'), (64362, 'fc38dfdbcba6abf525c39c3102180c812a5a4cccf0380dc5c3ea4c66bb4ec9e0')),
}
PRE_RAM_V2_CATALOG = '016c2233ea26f6f39c95899704e60dc039b1619c9ed01e4778c45028f897b393'
PRE_RAM_V2_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '356ba2f4df32c84412e20e3e1001406e99c98feb0dabf2fa1119635c631256b5',
    'function.accepted_exponential_v1': 'e031835ab7c3aa1f29425d5ef73f99fd1e4afdf39fdd7ed20360a1bc17d87082',
    'function.accepted_pchip_v1': 'de2bbe7a7693b839efdfa649da9c5625b01aa6ffefacea99b8c88a1968e1b4f2',
    'function.accepted_polynomial_v1': '71407ee8966b2b2be56f897f024a290dc5a01af685c16058e1a95576f991d93b',
    'function.finite_sum_v1': 'd8c3b5b87aa0fbf71c9a7eab4b246f101e0bb68632a23f75b6bc46eebb89baa6',
    'function.fourier_partial_sum_v1': 'f4e6f535f877629dd695984de7f41c53b74f3cea5124eec0b58482f040a9fdaa',
    'function.functional_series_v1': '1f65ae9c1342758dad2a2d8a7dd32df39f515e633beac1d154f315dd67407d9c',
    'function.koren_static_6bx7_v1': '94176fde6deeeb3c64784ab7162d459fcb8f3cfa9105265a2ac4c0e1b67c8224',
    'function.laplace_rectangular_pulse_v1': 'd55a4a1e05ae047ceafd5865eb0b5ae0c76a2906bc24ab0857e845ca84459832',
    'function.physical_surface_v1': '4b08126d088722932145f3d6ff4eee18471360dfaa3fcb220cf71bdcb23c9736',
    'function.piecewise_real_v1': '2db222a5e55542f631396acca263e9eb096dd1708a6d4cb8160c9a349b102244',
    'function.quantity_nested_polynomial_v1': '8ad47d433d73b89bc85236490a97f86516886db5aa10c9cc91a5bd89390a6b7d',
    'function.quantity_pointwise_sum_v1': 'b0e2b6f4ee19cf7bb0b577654d45b354652e930f94153dee023bde824e94ac32',
    'function.quantity_real_ast_v1': '0fbaabd10b31ef185a6df00d9b23cb4bec92af811e48e922c37820abb89d3370',
    'function.scalar_real_ast_v1': 'e1558e1989599807e260153b6259f3636f4821793b4a0f019353a376474e2f39',
    'function.variational_quadratic_v1': 'd9870d9ea6bdf8263847d8a8cc50ab1a096d5628c70264da34f1cd0b1dd29510',
    'polynomial.scaled_binary64_v1': '855efa515f6b298fbe21d55c5dd8a476fc20aa33859f604e28baec29c454bcb3',
    'thyratron.ge_2d21_formal_v1': '4c04054527762667aac228ed8bf9b882930bf1ae05a51a40aee3790601049265',
}
PRE_RAM_V2_SELECTOR = (864903, '98f70e7f27de0514974c483afc0e3bf77d66ded6f292435fc1c800c4b5dbd535')
RAM_V2_TRANSITIONS = {
    'app/script_jobs_surface.tcl': ((24610, '355a23fb1784dc5bcb330315506c9c26a09bdadff5bc6c037209ee4636ae5f11'), (25631, 'f6fe94f2d9974ed61cdb1731b2a44981e2f93c48b658faca7ace54fdf8426883')),
    'core/python/gxtxt_job_supervisor.py': ((161857, 'cf791c19cff583b06256b344d19a11bec6cd653281a59e10226b2ee1ca2c22d1'), (172057, 'c971a00c18331237d278d96447d5dd9eff5cb5f397a3aa70ff499fb1093eca31')),
    'core/python/gxtxt_job_supervisor.script_bridge_policy.json': ((249839, '1d3956e5c3276812f88747cc9e3797ca5203ead1ad4aae98f20ce4248480621c'), (266203, 'd2e45227b7bac92a1acc4d69f19deb5210f0323cdc2e12c685171eb074d25e44')),
    'core/tcl/dataset_preview_cache.tcl': ((80259, 'e13723dc68944342de74c0090a888d7b0df9848c64fe4f5086a8be90384206a5'), (82349, 'c9976936891593a9f89f6c47d4339f0d9ee36a02271062328d33c351c064029a')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((297589, '5db9321f55973dcb942daa3667eb730f106d322231985153a8813981bb7f7790'), (302592, '0330e0a9f4022740960efc26dab42216f10aad15190247897bf172a7d30fdad1')),
    'core/tcl/script_job_api_v1.script_bridge_policy.json': ((717556, '2dd5bc65b8f728e36caf23e5b98889956612c5c48c97e0ce06504f5ed1010bcf'), (775562, '4ac270d91d767204165b8aaa1ae354e30aa09699048eb5da3777925bab26ee7a')),
    'core/tcl/script_job_api_v1.tcl': ((116259, 'd23449a80b54392575c9c7e1d420c264d15a60dc4d04a81bb67dff8cd671c6a3'), (116414, '6648e8c3018bd7aed0d6e956846bfa3adca3c4ee475403d5c9a168e77cc2db42')),
    'core/tcl/script_job_request.script_bridge_policy.json': ((778, '19b3fa5d16a3782b151714936418a1ef54342a8ab08485a993eade295ca11ad6'), (778, 'abc5f2e652a7b7a002c21e5d7133ffb87eed75fd210235914b1b2e4088f9139f')),
    'core/tcl/script_job_request.tcl': ((20249, '75ce1d5835d1aa81615469dcea899a0867d4e52ef12138bea3e37691cac57a4e'), (20864, 'a8dcc4363101479b132767f7cf12dde0f3ef955847a979a7d5d5cdd88311eb32')),
    'core/tcl/viewer_gui_laboratory_v1.script_bridge_policy.json': ((37931, '00c3bc6d8be14370c64b8c5cbab3284f1cbdfa46d22ba7a00d042c4ecd1b612b'), (38665, '5f99d1b24eec692c20316cce5ceaf1843d427e0aa21a22f1472a089e727f5d9a')),
}
PRE_RESOURCE_JOB_LOCK_CATALOG = '1f2b25171133a9feb664df887d645d68019971130edd4441f6a6f63fbd22fe80'
PRE_RESOURCE_JOB_LOCK_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '24e8c7bb5e40223c881c23ccf2987c806137e6883d3ff8fdbbd8410fc676ff8d',
    'function.accepted_exponential_v1': '88172a07febeeedffc43aaa59762946eee697056e65c8bf392a9d295c9b67805',
    'function.accepted_pchip_v1': 'f59d484db5cf84e152901b2ae89eb6bdac27b05b12511ba1c688fa0e5d57e26c',
    'function.accepted_polynomial_v1': 'a5c1497744ac1e7cef6c4f702d1749d6f1fb958dfb64c572894d195e6db6847d',
    'function.finite_sum_v1': '4145f2d0de0c795a8f7b531e2aacbf4cbf90aa9515775623c4b11ab29bc6ef56',
    'function.fourier_partial_sum_v1': 'e5e44406a0c1c094be77c9d2530c141354ecf594188e218f8118add5870a2fc3',
    'function.functional_series_v1': '56564c0547375b70076b51f06009512d9c5d270289ea2368ebac10b7700b939c',
    'function.koren_static_6bx7_v1': '51f6e4f2d4c66b4be743cfd386ce2ab64bf9a7f6da73dd6e08c2b68510c05d6a',
    'function.laplace_rectangular_pulse_v1': '25293a3a3f772006aa01ef13309f84f9d9a355612a5c58bff477e52c69b822b3',
    'function.physical_surface_v1': '0ea75feaec25087170550cd948b5ce0f4cfce72e9b5ee5c86c34497eac9b1094',
    'function.piecewise_real_v1': '5e4b24830c7af0babe721bcc70c20f52cc7d0956ac1fce8c6b2ce8357c756a24',
    'function.quantity_nested_polynomial_v1': '9d935fdedebb92a0dbae0c2167f3a7f072922039cef7b73890b5d92d073d705b',
    'function.quantity_pointwise_sum_v1': 'a942573c78e537bbf7888d5a908b7309ac0ee313405fcad3654b59c854671d76',
    'function.quantity_real_ast_v1': '1dcdf4c5e9fbb57267a8af2e783ff3ab9c33dd72c07510e333568b291fad39c1',
    'function.scalar_real_ast_v1': 'ce97667fc850412ddff63b53bb34a30888cceb64bf2d27768eec0339471e1d02',
    'function.variational_quadratic_v1': 'bc20c0d6ecb50d09c300a2b452a4e80d2cddc09ed3edccd5dcedc9f5a7ee7c80',
    'polynomial.scaled_binary64_v1': 'da7469b8183363064cb61c8fc7812f8b939918100ce97a2baea690e21bef7e9c',
    'thyratron.ge_2d21_formal_v1': '6577dce5ed3ef2d2a14174f6d473baebfe0d332401b1037ad91787ffa6527a8a',
}
PRE_RESOURCE_JOB_LOCK_SELECTOR = (870275, '3675df5dde0d1d8740830785a649a5981ae8a152e76f4c80e5afda89b6774f6e')
RESOURCE_JOB_LOCK_TRANSITIONS = {
    'core/python/gxtxt_resource_manager.py': ((66381, '36c7edbe11c40ac2fa048b7751ff19ee853f4d14b4d683b9de2a14c26eec7349'), (66952, 'afb4de2fa519bf8935606b2a7c5c1772e2ba722c68d2bb6e5cfce4cff1a09384')),
    'core/python/gxtxt_resource_manager.script_bridge_policy.json': ((52534, '0c3fd835fb08d1ae781a93a8c8da83f8ade3e4baaa866f1e783013ac20a45968'), (59559, '020f364b28cf2ee62e968ceeddbb00b68a45eebe9f186d83107d88716cf7c14e')),
    'core/tcl/resource_management_api_v1.script_bridge_policy.json': ((337082, '34cb87e6fa297a950b3c8d5f26e3e0da02786b8639f8a0e7502a87fd109ad1a4'), (371125, '1eef7ba15818261a58f07a995feadb7b5c164ab10e0c15f5169aafd0483338e9')),
    'core/tcl/resource_management_api_v1.tcl': ((34594, 'b4a448b6775fbe6e55f316a940f77f459f53ddd66ff4ba70c987fffa285f4aec'), (34594, '667d1ab5d676150a56b5b850bf0a3d57afd012757b436f83c3ce4a287b3fee5e')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': ((302592, '0330e0a9f4022740960efc26dab42216f10aad15190247897bf172a7d30fdad1'), (309319, 'b4612a73c849d2f1798281d9de5b644ef21738b9f75c66438aa9f8965719927d')),
}
PRE_QUANTITY_EXP_STALE_CATALOG = '8d3fb4ab0f70a906734f2905fcbe3ad175cdc60dcb9213bfc49386ab3c82c5a5'
PRE_QUANTITY_EXP_STALE_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '4ad82d8da44bbddce3580259457c3c91497ab6aaa704347699bc7d10454c3821',
    'function.accepted_exponential_v1': 'bb468b1eb95bcb7b363f9c44285ef57c3dfd6339c7e3bed0233fca258a8a4699',
    'function.accepted_pchip_v1': 'a17435a33bf7a1de035837c80de3c582cd299db87a2128b9e5c521da1e8ea754',
    'function.accepted_polynomial_v1': '191f406275a24071d673d1dd996edff356e89ab606d98bec4876eab25cc9cfa1',
    'function.finite_sum_v1': '47054e5bf2f2ea649c6018f7ac1313635c98d2515d55dd56806c6b1641bc6bcb',
    'function.fourier_partial_sum_v1': 'cb1935b664626c2e499b685aa293311272c1505cd342f69c0de0cdec60575c3c',
    'function.functional_series_v1': '589a40173eb425b2fa0d9af2a5b50fe17c20f4a5cba983d75c2ca1713cb4e99d',
    'function.koren_static_6bx7_v1': '75b2e4ed56aeea9b7942521375306558504172d7a675dabdaafe76767e23b4ea',
    'function.laplace_rectangular_pulse_v1': '19f663185d5688524d052ebda38d20bf55d34d41a3c47d3e90a8e17c8f430460',
    'function.physical_surface_v1': 'eae206282b6b6c520dd4a45d96a2713c362e4ec3a6795fd50edd1bb51da907cc',
    'function.piecewise_real_v1': 'af7fe91a2139412d086d428c7c2c831205900c7534aace0d36f06397ac362074',
    'function.quantity_nested_polynomial_v1': '8746a3f6d3dd24a54b2a70e1fc961330bb126a89e043cbe475e8e1ffe6850706',
    'function.quantity_pointwise_sum_v1': '6f14f37fc8a1f78db725ddd851433ce82549ee64e9cedc19d5298e7aa8eabb19',
    'function.quantity_real_ast_v1': '45f6d0cd8ce44cb0161fc8501ec6b7c798107cc8af8f652ea7b5100b9c1b7b3b',
    'function.scalar_real_ast_v1': 'ec51a8c6b6bce25bd1580407d0852069cd3477cfa9e773461312a36106e8dbf6',
    'function.variational_quadratic_v1': '8929b1ba5590f9c2e8a5071e2def9a20db4ab689ba11f318b5915996b16dc6c7',
    'polynomial.scaled_binary64_v1': '0bbf0058ce59b81a8adf43a11050090db3d2deb4b9f836f73be0b71041b3f691',
    'thyratron.ge_2d21_formal_v1': 'eba07a1db64cbc4db288d15272f049a3ed166686459d06a27943e2e436e0efa0',
}
PRE_QUANTITY_EXP_STALE_SELECTOR = (874951, '7ec725896c6a5bf78de5f4d35054f9266975001ebba9785a8082458c398f76e9')
QUANTITY_EXP_STALE_TRANSITIONS = {
    'core/mathematics/quantity_expression_samples_v1.py': ((8655, 'b7e07df31818c986447adc5c0d9ba46077abd9848f86a3fee4825d52d9f58570'), (8783, 'a3e3c775932cde4c3f7d033cd92678f7bc225b82d4cbd630f42653c93862804a')),
    'core/mathematics/quantity_real_ast_function_v1.py': ((28809, 'b8aa8241aef90e669ac1872ef1b68a12270e059100073d35659bf2b12fb6244c'), (29186, 'b76a641a30c9fd49874ed5f4333c31e891faec764287381bb430691ee2755a38')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((50770, 'f8260dc3f8a90b47eda3cddb0b61af6a091545d206cdcf846e747e0e8830c89c'), (50952, 'b41bdd9c6af3a956c40bf23dce01eaa0aa9b11721bb0df87283a785073f79d11')),
}
PRE_RELEASE012_GUARD_CATALOG = 'fcfe3265637b5e35c08611f03143c097515985263cb8dcaa7f5866a9254a733d'
PRE_RELEASE012_GUARD_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': 'fbb9cde00e50661ec658cc11693c6f63f8fabf7ec845136a55104dd659be911f',
    'function.accepted_exponential_v1': '3cb407010bdce44617008ed8be31845a41dbc7182d2069fa6c0cedd26b823e4a',
    'function.accepted_pchip_v1': '7ad312bfbb1d5a4de60e9639cf49f9ede5e30e30396d1f56bdf62706ed65f503',
    'function.accepted_polynomial_v1': '05b44ee52bbda34de69443d8fef04000f6d064efb45182eed65c13ba3c85907a',
    'function.finite_sum_v1': '23a1d6f1ee61cce8260599968952191162d1aae4ed0d89ab195f62fbb69d21cc',
    'function.fourier_partial_sum_v1': '03ac0983fa869901df7a8d67da9317aa357f0fe94cbe810e07f2b72d0e4a5269',
    'function.functional_series_v1': '196082b2457a7fc10ae3d169c0ab6e8f8c1e586836a54821bda1be0cc8eac3a0',
    'function.koren_static_6bx7_v1': '4a14cbc5b60f805bf5e77ea8ab0cf1180777ea1b7ec465b31227dc7fd1ca4e18',
    'function.laplace_rectangular_pulse_v1': '8352c97a4885181a9b91c961a8c22a7ce4f85024963be10b708f915b058bbd5d',
    'function.physical_surface_v1': '94d9926bae0eb50b7720765534fc29a7588087dac6a005b047d1137e6d4bce51',
    'function.piecewise_real_v1': '82950247371525594add08bdbea819a84ef9a15178a0b3c0b5cabefdcc30194f',
    'function.quantity_nested_polynomial_v1': 'bbec79572b839b3b5a82f3be07a9a7397152229cf04e6848f6343d5b67760c0b',
    'function.quantity_pointwise_sum_v1': '3b9bcbff94e38597a888d2ccff537e4e46f9748820781ed8eba0f235cbb29c44',
    'function.quantity_real_ast_v1': '7a29a785d3dc523d72bd2322e17d81c449e41bbc4c754c7589cd326f618d5c40',
    'function.scalar_real_ast_v1': '5bf87f034fa212a6c9d891cb291403215cddb92af3e6b4062c41f0266ad48205',
    'function.variational_quadratic_v1': '278c8646f63ec71503672934fe4b43cd65885d2a0c1a4b0b623c33607d180f1e',
    'polynomial.scaled_binary64_v1': '1eb40626a9c9cc264df35d2fa91724ec9f5236ba65213bf1c8921142deff2d66',
    'thyratron.ge_2d21_formal_v1': 'd986e4b085aec1dbb6a1722aeba36eb870230a419a7851c95ce7338c41336232',
}
PRE_RELEASE012_GUARD_SELECTOR = (879365, '11cac7242bd96ffc8b36ed26ae8f9e96e6ef5cca1303caacd6f8e270062b533d')
RELEASE012_GUARD_TRANSITIONS = {
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': ((26745, 'ca7b5a24f12420c3a9a5d28f518e98edafe3ee7249ce4b8867f866463136d311'), (27012, 'c4d6a6069d0f65a6a4ee16b123d88e70cd4325edcc7cb9572a776a6cbccabadb')),
}
PRE_WORKSPACE_CURVE_CATALOG = '7f9d5633bb1d3e4b5dbc2245ec8a328e16868567587a31e1e20bdf48f914cdd9'
PRE_WORKSPACE_CURVE_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': 'd97d4d79bd402e4e6eb30ac6bf79ef284eac7a80b2a60360501857369ed19833',
    'function.accepted_exponential_v1': 'c937deedb823109c9bae014564e06e0ee1a5918c1bee5a32c147edfe9f3b11b6',
    'function.accepted_pchip_v1': 'ffc8683a84f48df9a216bb5c1776f07eb59e43e690315d3c0c471f6e0a1c6d51',
    'function.accepted_polynomial_v1': 'f89baaf82021584241f72b1148d9318588072d9d7980b57a00f953423cd475fc',
    'function.finite_sum_v1': '3700bf0830b0c8c92f6c9b56ae479fa54f5a7eabb3c740e162ccecb392cb2142',
    'function.fourier_partial_sum_v1': 'f8868c8deb29edd51775cbaab96a35eef65f0732d8a39bb5d5dbbcf94cf8af85',
    'function.functional_series_v1': 'e0c1ac9302437c693a6a5e7f0a08af40726602d8c31250dab62238d970242f00',
    'function.koren_static_6bx7_v1': 'c3d020774c6a965360d0934982979a2e41517d342ffecce50e7a3cf799f8eda7',
    'function.laplace_rectangular_pulse_v1': 'b5e59715fc936df4bc2456278fec0c3d50ce6bdfef91046d8b1142eb2b355e35',
    'function.physical_surface_v1': 'afce93bea95710fc437f34724925974feafd43d17540ee5f8a953ca14337ab4c',
    'function.piecewise_real_v1': '174389c9fd5a77e273591574dd4a94b8ac21c43d34803e477695e56cc564ac95',
    'function.quantity_nested_polynomial_v1': 'af4dbcd600e3d018d3b6dfcf12d748fd0f1407f1ec0107ec2d8cd93e0ec383f2',
    'function.quantity_pointwise_sum_v1': '0406b03c8805e805810c37187052944a2c8228cd16f3018d5eb381aef7c22ca1',
    'function.quantity_real_ast_v1': '07dfa8bf8f9aaa73622674a6cd3589fd4f6dbd48787137db552598a846de4de5',
    'function.scalar_real_ast_v1': 'f7de2524c60fa213886f4548a7defff23332f950e2e7a83c9243309a50d42b49',
    'function.variational_quadratic_v1': 'b58a1cee68355134f4cc601c6c651f9a3af2e32257ab6e9714ff37966a590be6',
    'polynomial.scaled_binary64_v1': 'c97c9ebd18fd26a898ebfcf3f7bb88a5727fb67756962fd9a6c7342528235b88',
    'thyratron.ge_2d21_formal_v1': '9c28744ccb159a68345e0542145cb4211bd524f40ff830d2454b21a54ed9fc68',
}
PRE_WORKSPACE_CURVE_SELECTOR = (883141, '511ba876b0b7f7b54427d50fafe83f8fbcaff76047eb5b89148c227469589033')
WORKSPACE_CURVE_TRANSITIONS = {
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': ((48228, '054b212de3c09480ff62078c9722d75ca7d3f5757cf0bf860191a2c6ddde3623'), (49374, 'd5f26209ab141a25fb3150ce2c76505ce1485aa9ef1e92675bb288f530a636e0')),
    'core/tcl/session_workspace_api_v1.script_bridge_policy.json': ((27028, 'cb011fb5cae3105e2d10219951f780f9dd5f401bcea5210f430df70c0610f728'), (41843, '761f97eef7df57d7d5ea2cd8f1a05551c51b76b89cd866b4747bacae0cf65faa')),
    'core/tcl/session_workspace_api_v1.tcl': ((60945, 'ad0c577161072fe8d12d7c0ec4c6fadf04f9294ac3a2848f1cbb33a82565fb78'), (61337, '5a9e6fd51c270bb75c7f1eaa95aba5216b449df67ace089204ec50d0aac5ed42')),
    'core/tcl/session_workspace_gui_host.tcl': ((39599, '8803fc280443cfc971712aa17c84f88ef4b7017c36556b084838799098902f60'), (40442, '7573d34218858f6a0ed84b8a1db2c00be44fe9317d2d4d047143a31edb7584d5')),
}
PRE_CURVE_CANCEL_GUIDE_CATALOG = '89ca532800ec6eb5ec8b6a4752ddc54f8fb4f346b83b38d8e5ff7f4c88ed6073'
PRE_CURVE_CANCEL_GUIDE_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '851a3a1bcdb463b3680bacf2b5d9ec018c08fab826abe07f661adbce0cbe1dae',
    'function.accepted_exponential_v1': '45fe9e021006755c26cb57ee0671007409ba81c0989d5ba8b3f1d5e7133e74ac',
    'function.accepted_pchip_v1': 'beb9db4b54d95e32f35f91fc37daac7eea0752ea6a88976b940a5d67317e4e9e',
    'function.accepted_polynomial_v1': '5562eb5ca1d9725ccc762fcd685dd7bbacbc4511f3e6d8d2a218e11fa6319ce2',
    'function.finite_sum_v1': '4e203ba7bc2daf18bfc277cf597efd33ff2f7473d779d893b7d31e93fc3e38ec',
    'function.fourier_partial_sum_v1': '8ee5fb5b11a24b8e912b5804623ebf4c158ebffbe5a14a17cdedc0c482468eec',
    'function.functional_series_v1': '3bf57afbc43513e0399596e54730253d17989f61bf0ed3996a274f45268a9661',
    'function.koren_static_6bx7_v1': '26f916a50e7b43e12b2b66cd07d2507f76fa68c1a4f29ce6500479c33b4d8044',
    'function.laplace_rectangular_pulse_v1': '9637c6b85647c9f5f6f8ac594b806ba248a6c6b06e372b65b181ec2c6298d38f',
    'function.physical_surface_v1': '30707f42aa7933b60fe7da93e0c1467e2e411b19c7144d42c901e96e7772767a',
    'function.piecewise_real_v1': '61a3052973c0a9743f1ca0b3b5ed406b0369ef82331b7b9c90ff7a59108b015e',
    'function.quantity_nested_polynomial_v1': '3a7067a3badfa64cf9528e77753c4101734b143bc65f4bf3ecf5a1779bcb5f50',
    'function.quantity_pointwise_sum_v1': 'd49bc0356eaf43687e3658e05a831e3d0c692833fca6fde82e1cfcc19772fb3d',
    'function.quantity_real_ast_v1': 'ff0f1a70391de7cc02325470df1b40c08bbed5ad411361fec870379ce405c420',
    'function.scalar_real_ast_v1': '147b8fb8356c51a7bf03af495924ae679c62cee1bb7d46709de97ec062d976f1',
    'function.variational_quadratic_v1': '268f76d1ae389e0d3d48f6c93001266332d5c5438e6e3996f6d5d6f8c77de66a',
    'polynomial.scaled_binary64_v1': 'e0568f9591eadfd57a12ae6e4bf37e38a0a3135b2330fb1d1c23ec0656652cf6',
    'thyratron.ge_2d21_formal_v1': '6f6e52dbcf32716031a2ac916f9bcdc734ffb7f983b11aa8dc4734471df673ff',
}
PRE_CURVE_CANCEL_GUIDE_SELECTOR = (887538, '906c9cfd7e21935c54a6aad42d3f7d055ac614480d99822ddf46b835e8496dd5')
CURVE_CANCEL_GUIDE_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14436, 'd9de20c2b47ac93a579ceed2f284ff69bccf9af81044ccc1910b98559e506885'), (14556, '4c2a9c15ce471d701180f657d5731ceea1272df0e7d8e377e3fd3430d4c5e9e1')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14436, 'd9de20c2b47ac93a579ceed2f284ff69bccf9af81044ccc1910b98559e506885'), (14556, '4c2a9c15ce471d701180f657d5731ceea1272df0e7d8e377e3fd3430d4c5e9e1')),
}
PRE_MANUALS_98E7_CATALOG = 'ab831db9580b9b185a02aecb5690197d4224edaf4f28027132a556b8c9e7164f'
PRE_MANUALS_98E7_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '3a4b3da248ab867732d59ef39ce9e91372c7401abe6528226709156846a78259',
    'function.accepted_exponential_v1': 'f03b6a74d7b12a2fe04978bd51891348a84abea696ba16b84174b0c07c41497b',
    'function.accepted_pchip_v1': 'f417602b6956219fd05cda7c9b4e31afa678b090ee15e9d7208a389d6937ecb5',
    'function.accepted_polynomial_v1': 'e0d960516718ed87caedab5c738043f56dc6e285bb1aaacbf322e37c3ee72ff5',
    'function.finite_sum_v1': '588daf439d15dff2ab7f8bf795c433ea498f53218aff4998e2424d85f17e2e81',
    'function.fourier_partial_sum_v1': 'f4e4aa20fc7677248d97a35a09a42e3719f6dd2302f82617320a7ff4b8a4bf82',
    'function.functional_series_v1': '9e3e64e41a2f0235f3bda2c82a293d72d7a4d3ba2cbc35a7182590351ef05021',
    'function.koren_static_6bx7_v1': '89f8db163f70e3942ae4799c894f435550b60f0c325a9bed8d838e12abac29ab',
    'function.laplace_rectangular_pulse_v1': 'b5499100e6fbddd9dd2539bd9960ccd068c49440da35c472ddcc441a6ed58f1c',
    'function.physical_surface_v1': 'c363383b26b02bd43973e6aa51c0daa789460eaa87aac063c639d80a34952cf4',
    'function.piecewise_real_v1': 'c5def9edf3e4f1bb110ed517d82202bed015eb0c4738e6ef467a5654eafbb8d5',
    'function.quantity_nested_polynomial_v1': '14f9675476aeb342ae8a8640abf982405e0c7a84e5b6ff2b27d1844a1f4207ab',
    'function.quantity_pointwise_sum_v1': '5bcc707b213c020ab6f1246a8c03fa8b561f3778e6576ff6e92f4d117e23b4fd',
    'function.quantity_real_ast_v1': 'a65749edefc3d79ca93bc9ea081a5e964ec54f88b34caa63b6a9bcde97e5f697',
    'function.scalar_real_ast_v1': 'c19b5283bf0d3c411a9fab538f4989745af29d06073d7f98207c49578c6a1606',
    'function.variational_quadratic_v1': '9f66161ee0e0a220afa5403055e60b76da96ed6cf929221dfb375769ffa2bcf8',
    'polynomial.scaled_binary64_v1': 'a6e9230038b937101c8f593cd527b75192d231da77e5ad69cb2fb2c921dbe413',
    'thyratron.ge_2d21_formal_v1': 'be5b3b3c0471aa2d1f84acf9a7266c0432e5a09bb4e8fd9c2402a1f8c5e64f60',
}
PRE_MANUALS_98E7_SELECTOR = (891599, '049486c9d998a3891555e91fc320866fe2a397da7759fc84a93b3bd0dcaffaca')
MANUALS_98E7_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14556, '4c2a9c15ce471d701180f657d5731ceea1272df0e7d8e377e3fd3430d4c5e9e1'), (14556, '8acaef0394d1346fa48352181de970f52c0256b84d1f7f3c814c68801b214a6e')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14556, '4c2a9c15ce471d701180f657d5731ceea1272df0e7d8e377e3fd3430d4c5e9e1'), (14556, '8acaef0394d1346fa48352181de970f52c0256b84d1f7f3c814c68801b214a6e')),
}
PRE_GENERATOR_PLOT_CATALOG = '4a29a4bafe3e3d6c8754c9f611bc9e4c108372815b75f08bdfcb0665faa22ced'
PRE_GENERATOR_PLOT_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '3ec76688efe65ec38ae22066646647039d3dc47c6c87d69e88e7d864fd55e69c',
    'function.accepted_exponential_v1': '8eea69ae1d4a0dd4c30c716849951df068030df2c35e47762bfc32c0c2e71cf6',
    'function.accepted_pchip_v1': '66d01f09043d673d463fbc7bb3872e176df83c6d682a5172eb10b889a423f219',
    'function.accepted_polynomial_v1': 'cdc7f4f91d766af80890dc33bc4cbb54d922f9e767cb685f0d0d1078d08143ed',
    'function.finite_sum_v1': '9e7dd13fcdbd2cbea97094d0b69509f2877b05dcfabc4c41839be82e17b939ed',
    'function.fourier_partial_sum_v1': 'd9fe823db688d72fcc8cc5ecb7dfa89717a58528ab143463f6922a2b9214b863',
    'function.functional_series_v1': '3089ad89f90113783c4b8e4be0b22c06e88f9a7ffccfc394b64bd75fe03c9803',
    'function.koren_static_6bx7_v1': '7715b8dd2533ee579257fa9214b8286ff55ab658aa77f36b6204de291537714b',
    'function.laplace_rectangular_pulse_v1': 'a76b5dd326cee3fd922e0bf8d712473714e9ebd873449142e7766fe24dcf6e7e',
    'function.physical_surface_v1': 'a32089ce1bed32fa2b08f06c8682de9d4e5b59dd1cca93c4e5fa4b6b954c6c0d',
    'function.piecewise_real_v1': 'f76d8d74a93401932c4f3c168e99b9ec8b620ae8290b813605e357b143dbcd6f',
    'function.quantity_nested_polynomial_v1': 'ccff289bd2cb3b37c9e18610b6694a2746bde72f941f3f254d01251216156cee',
    'function.quantity_pointwise_sum_v1': 'b3e31682aac25942873941180e4fdb62d4f6293cf9a1075e832e993fe08c208a',
    'function.quantity_real_ast_v1': 'e174aab4119053aa11e11039c3c0b5da0296a2aa92c688535a050a451620614c',
    'function.scalar_real_ast_v1': 'fb22ae21907c03c3c250d0ae28c824390c87df7d63f9300bf23295147f33fe26',
    'function.variational_quadratic_v1': '466724304e13973f26ffc8644f244cee55ec6557717ad1cc489af0d7eb9b2cb5',
    'polynomial.scaled_binary64_v1': 'cf349287334d7943a3af5f1564acb4c5bccadc22e73fedf7b0d0c1cb5a1decc5',
    'thyratron.ge_2d21_formal_v1': '2c5e36a5da1e29e635d32748034bb836372b004b5ad18267bc6b1ca67fda2c53',
}
PRE_GENERATOR_PLOT_SELECTOR = (895492, 'c4aa60bb285867b2e8c49856878740a0875a9a2e7fdf51feed253289ceec4ef4')
GENERATOR_PLOT_TRANSITIONS = {
    'core/tcl/session_generator_library_api_v1.tcl': ((78109, 'd78c0fe64374637157da294467a42df0f1c8e1bd2687928b1fc749abb6b1a312'), (79103, 'fcbcbff188ed4d53611b06660a8f8534e92b4f16861dbce15fb80cf056413241')),
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((165177, 'bb19390a94e97d5d2b27e8959222985b8abcdc0dcde1a7b8aeb53b0072e032f4'), (172723, 'f724eeef8bc7edbd6a27755c5211737238dc8e3c2e2a9e912a1f3869da07e01d')),
}
PRE_PLOT_API_INFO_CATALOG = 'fb3b0012ec6b1359be6c1a6a97f4fd983561da44d4d3a958ca63d7ed7f8ccdbb'
PRE_PLOT_API_INFO_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '2de2377d7ab2f6ed364f1a72609eba294bd10023f74c2d984e4ff4f9a91a0a81',
    'function.accepted_exponential_v1': '684f043772b1046a21f10302248dd4add9b820e7cf6d74aa31ccbc9d29eb40b0',
    'function.accepted_pchip_v1': '865d1b525c8783f6221e9b7b38a6f621fbde7f17f2b6bec24be63439523eaf71',
    'function.accepted_polynomial_v1': '1c28fd6cd6ccaf6e7a934c6ee25daaee0e390b79d0b707d9ede6b4cb156d7fdc',
    'function.finite_sum_v1': 'a59dad3d87c0ce2ec0921b95dc0e59ebbce5c68f6959b810fdf1080a3fb5cc05',
    'function.fourier_partial_sum_v1': 'dbde21f3b20bb6a6eb0918eab4992c444f7e7b772003276273ada6931d6eb770',
    'function.functional_series_v1': 'ce6949ac0fb851130082644ff01086b1d67021ea626ae24b4ee6a4e8d41cc157',
    'function.koren_static_6bx7_v1': 'b9513c0897eb51a271db095590267e32059d7a6d31527f389c020f3c251fe551',
    'function.laplace_rectangular_pulse_v1': 'd3a6f8f921554323d0ef81bc42a082100711156e481a8634ff9d8d0aea45e4e8',
    'function.physical_surface_v1': 'f1f4df35b14f2f4f4224f4aa416322663048ea9d942a5a401cb7d66ef42e1c34',
    'function.piecewise_real_v1': '8b0e23a0bce2f2b203f4f99c2de98f65bf57b56103977a3d8dea80e9fe28def3',
    'function.quantity_nested_polynomial_v1': 'f3d1b3f896e7eaaa2d977c5e724b28b14ce3221ed9d677a523f248055e8fa009',
    'function.quantity_pointwise_sum_v1': '58725a8efad32776cc7ce5edc476b0827922c801d04303bc366f5a83c0e6a278',
    'function.quantity_real_ast_v1': '346fa722e01c84d72bd844a50ddfaeb6a43f1e4eb9bc83bc10a702a94792c45e',
    'function.scalar_real_ast_v1': '16374618a3ccb331a2dc778f71b8c6f71ca4cf4d22b9c104aa29f8156dcee13c',
    'function.variational_quadratic_v1': '4a6d19e58438525f202fb4ca29967f8da129bacb12f35610d1a47313fa62430d',
    'polynomial.scaled_binary64_v1': 'f7ee2f124fdba1f87cc0421a1f63f4be1bf1c3692121b2026fea55adf2157ebf',
    'thyratron.ge_2d21_formal_v1': '9815bfb1246a4fbeb0f2c0b5f04925e88fef305ba8439c9675f7453b5c6a0558',
}
PRE_PLOT_API_INFO_SELECTOR = (899459, 'bce2fc40847cf3cb37f2703647c1bec914b5ab6590f9438e792c43632cb0b6fa')
PLOT_API_INFO_TRANSITIONS = {
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': ((172723, 'f724eeef8bc7edbd6a27755c5211737238dc8e3c2e2a9e912a1f3869da07e01d'), (180499, '1a0713051d2370b5ce47027e63f217332fe7f1f6391bde826d83492eb96fbf17')),
}
PRE_STORED_FIT_SHAPE_CATALOG = 'f0fc74c18bcf3ea2d3f03407d4e21b572cb65486ca1e141dafa890084c470e54'
PRE_STORED_FIT_SHAPE_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '755db765d08d9e583369de718e6904db6e927e04ec942cd0f313452bdd13df69',
    'function.accepted_exponential_v1': '47563f2cd29e61525b08c04386a910faeb6670866a136509aae0beb2eeba17f0',
    'function.accepted_pchip_v1': 'e5fbc554e6dbc417a316b8b857ee32a98a5173ed4e93e7558c46d700fee4ada1',
    'function.accepted_polynomial_v1': '8895dbad131bc45784db2be69e3a61cec17120509c6ab9ecd481196394e0a505',
    'function.finite_sum_v1': 'bb4fe85fce72a025daba1a8926fd71cad6400b81d051266c2c91588efbbc84e7',
    'function.fourier_partial_sum_v1': 'a6acfb23ff0c647313b14ad5a0bd63b8110c73cc3600e1c442bfdad2a20b2ad1',
    'function.functional_series_v1': '09cdd0766a6377b12504946fe1229bbd6ca08380dd1ea5e0f518220d65a1dd57',
    'function.koren_static_6bx7_v1': '75e787452779e4af75ece9efa8954809faf14fede2516c11bcdfab4b873a6544',
    'function.laplace_rectangular_pulse_v1': 'e4c2556affca484fd7a6e14fc511ee4223cfa99771d5a0c22115c3f84410ec82',
    'function.physical_surface_v1': 'b8f2abd41debbde13ce3c67c30cb70373f3ccbf7bf7a26664d92ba72d830d5cd',
    'function.piecewise_real_v1': 'c7bf6fa573c7ac209caa19744d6c5d7bf5006e6e33b3e665590f501ace6b92ad',
    'function.quantity_nested_polynomial_v1': '4362a63217c239c25a09b10dd01e4743df21e9304911c73e6cd639ae19a088a8',
    'function.quantity_pointwise_sum_v1': 'bc94b55f972eb6c2fe7eadaf5dc2e043566f3952b4e00da309ba362633a708fa',
    'function.quantity_real_ast_v1': '41e101a99195da145eb5d8a0fe3b12fe3fbaf1c3af204bba9e75f21995e63bad',
    'function.scalar_real_ast_v1': '05bfb28fe1b50c2673360a0f69cf77d9d5bfbdb5ec7b56ed8d0e975bea892256',
    'function.variational_quadratic_v1': '162dd6b635c0a50b797bfb773bc1c3dc4d486a429a79b03307e0e4ed270bf59b',
    'polynomial.scaled_binary64_v1': 'eadca01c1d5a0932653948beb6270d7f75538c622f0beeffa9a2da88a9003fc2',
    'thyratron.ge_2d21_formal_v1': '32e079ff80c88df590a6ed3f312c7cbec98e8c1c8fee1c313afe32aea10e09f9',
}
PRE_STORED_FIT_SHAPE_SELECTOR = (903189, '1816cade94d198f86758ff12b5bb8525fbbf610f4ffc6f063979a2caa8b4c528')
STORED_FIT_SHAPE_TRANSITIONS = {
    'core/python/gxtxt_accepted_polynomial_evaluation_v1.py': ((40010, '598315830fe5af28c79e71b00a663af2f7a31223b1c7d0fca6677fea4bbe3a08'), (47260, 'bf03e3c599bdb8750126f0864b078ab9bcfaaa0b0fa9fe7a368e70544b69e536')),
    'core/script_bindings/mathematical_model_provider.py': ((36626, '2e2dd78446d29d35a72384092bb9a775a52996a34eaafb5a41354cf7f24e698f'), (36741, '0cc5606a6d1e82623e2c49b48c3e563a5256212869e5b4aa010ca848b5cac9d8')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((312569, '03dcd4120e7dbf7b56e800e20d871e0086b523e4f8e7123bd6d6ead6c8b5caf3'), (316723, '218e003b405c1c2d684b5f6b9425826e67817bcdb2abb740b3dd94689ec04b9b')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((1028708, '4fb23be7c42241e80ec789d93914a0df1eed2b6d930d53d7b880161b4a059b1f'), (1033164, 'ed09b76ccd8d388f06a93378e2a3296349e1249e3c74208ac0e950efb42ab452')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14556, '8acaef0394d1346fa48352181de970f52c0256b84d1f7f3c814c68801b214a6e'), (14556, '94255aafdfae7f95aba3bc2db36f243d0567be5122edd84d7113431414beb72a')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14556, '8acaef0394d1346fa48352181de970f52c0256b84d1f7f3c814c68801b214a6e'), (14556, '94255aafdfae7f95aba3bc2db36f243d0567be5122edd84d7113431414beb72a')),
}
PRE_EDITORIAL_95C8_CATALOG = 'ba9afdf82ace07746f961dc2add6a2b2d102c46a172df0ca6a2e72f84a1100a3'
PRE_EDITORIAL_95C8_MANIFESTS = {
    'function.accepted_callback_descriptor_v1': '30f0c5a39501eaa4311fb80994e9ac276b823528ba6cc3ea3beac14cd8dccee0',
    'function.accepted_exponential_v1': '02d34c271a57c6e35ea2cf48a66c9e3181e711319739422e6f7a526179543a4d',
    'function.accepted_pchip_v1': '006dcc302caf601098d50fc445c5e80c8c81ad739dc646829fae5c80215ac4fd',
    'function.accepted_polynomial_v1': 'e5d77704fbe3e35240f2571a6584a54aa844cb9302cbae81ea1dc42748875f76',
    'function.finite_sum_v1': '67af18e90d5f2d7ce32668afdcd68617022062d326ee011286e2efb0a1169f82',
    'function.fourier_partial_sum_v1': '052b9121d48735a5d5cb98d0f148943cf4935fec7dd7470012bedc28cbff57ad',
    'function.functional_series_v1': 'e16bd852dad882cc21c1f1d6b574c480f2821848d7dc1549d1eddf62e812110b',
    'function.koren_static_6bx7_v1': '2a2cc037e956b17d35d17868f91761a4c6b61df8010429677145ea79af915d36',
    'function.laplace_rectangular_pulse_v1': '7ba9ec4b35447e790594ce260c1447061745fa10f2a8e0424e2f66daf7977d7b',
    'function.physical_surface_v1': '3ea999538e4e317a15159e5ac30935950396612924d59a3db7659c080add8803',
    'function.piecewise_real_v1': '69fd6d4961c1a0e384e0a248d775eb3548c5e4b6fa90a791ca86b6cb76afa3b9',
    'function.quantity_nested_polynomial_v1': '6878e8b8dc9dc3ef8c6015750a6d80a8f0c4c15956a2f2383392af19fce7a5c8',
    'function.quantity_pointwise_sum_v1': 'c6142edc6849ceae11fdfa2b1db0334b575a6f993c862f59a06e6b32cd54aa60',
    'function.quantity_real_ast_v1': 'c3777e890ada2ae07c2a98ff7761c343751dd31f3a20e679f22ff2cd5eef6079',
    'function.scalar_real_ast_v1': '9ebca7a6144001ef5a2631af22483b7fb412d48a21a968d15eafc74f8a8bbbfc',
    'function.variational_quadratic_v1': 'e04d2ca6905ab65d264b2ee94224c25184cc00b823d0e6c8977f35d56022c389',
    'polynomial.scaled_binary64_v1': '47357ee80b71b86272f7a9b7d6880fd7c88dbbb9802b1f56fc3f1a26b02f5e74',
    'thyratron.ge_2d21_formal_v1': '27792aaf2813c6532530f7300c9ba1a00c9f43a7c36033ff586b0672112e7fe8',
}
PRE_EDITORIAL_95C8_SELECTOR = (908084, '30e07dbf9c027c8a9dde6c28888c1420301e53c1ce2a66ce8c12886ffc1e9bfc')
EDITORIAL_95C8_TRANSITIONS = {
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS': ((14556, '94255aafdfae7f95aba3bc2db36f243d0567be5122edd84d7113431414beb72a'), (14665, '731ca1caf12e57c4933f1dc9721a3c2cec57d99bc8bb1d21bc770d616f119d9a')),
    'plugins/modules/viewer.mathematics_explorer/SHA256SUMS.txt': ((14556, '94255aafdfae7f95aba3bc2db36f243d0567be5122edd84d7113431414beb72a'), (14665, '731ca1caf12e57c4933f1dc9721a3c2cec57d99bc8bb1d21bc770d616f119d9a')),
}
RELEASE_MANIFESTS = {
    PRE_EDITORIAL_95C8_CATALOG: PRE_EDITORIAL_95C8_MANIFESTS,
    PRE_STORED_FIT_SHAPE_CATALOG: PRE_STORED_FIT_SHAPE_MANIFESTS,
    PRE_PLOT_API_INFO_CATALOG: PRE_PLOT_API_INFO_MANIFESTS,
    PRE_GENERATOR_PLOT_CATALOG: PRE_GENERATOR_PLOT_MANIFESTS,
    PRE_MANUALS_98E7_CATALOG: PRE_MANUALS_98E7_MANIFESTS,
    PRE_CURVE_CANCEL_GUIDE_CATALOG: PRE_CURVE_CANCEL_GUIDE_MANIFESTS,
    PRE_WORKSPACE_CURVE_CATALOG: PRE_WORKSPACE_CURVE_MANIFESTS,
    PRE_RELEASE012_GUARD_CATALOG: PRE_RELEASE012_GUARD_MANIFESTS,
    PRE_QUANTITY_EXP_STALE_CATALOG: PRE_QUANTITY_EXP_STALE_MANIFESTS,
    PRE_RESOURCE_JOB_LOCK_CATALOG: PRE_RESOURCE_JOB_LOCK_MANIFESTS,
    PRE_RAM_V2_CATALOG: PRE_RAM_V2_MANIFESTS,
    PRE_EXTREMA_SINGLE_ADMISSION_CATALOG: PRE_EXTREMA_SINGLE_ADMISSION_MANIFESTS,
    PRE_EXTREMA_LIFETIME_GRAPH_CATALOG: PRE_EXTREMA_LIFETIME_GRAPH_MANIFESTS,
    PRE_EXTREMA_RUNTIME_CATALOG: PRE_EXTREMA_RUNTIME_MANIFESTS,
    PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG: PRE_RETAINED_FITTER_PAIR_EXTREMA_MANIFESTS,
    PRE_RETAINED_FITTER_PCHIP_CATALOG: PRE_RETAINED_FITTER_PCHIP_MANIFESTS,
    PRE_RELEASE_SCRIPT_CATALOG: PRE_RELEASE_SCRIPT_MANIFESTS,
    PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG: PRE_FUNCTION_COPY_CATALOG_BOUND_MANIFESTS,
    PRE_ARTICLE_OPERAND_PROTECTED_CATALOG: PRE_ARTICLE_OPERAND_PROTECTED_MANIFESTS,
    PRE_PIECEWISE_RESOURCE_STATUS_CATALOG: PRE_PIECEWISE_RESOURCE_STATUS_MANIFESTS,
    PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG: PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_MANIFESTS,
    PRE_PIECEWISE_PRODUCT_SCALE_CATALOG: PRE_PIECEWISE_PRODUCT_SCALE_MANIFESTS,
    PRE_PIECEWISE_ADDITION_CATALOG: PRE_PIECEWISE_ADDITION_MANIFESTS,
    PRE_RETAINED_FIT_SNAPSHOT_CATALOG: PRE_RETAINED_FIT_SNAPSHOT_MANIFESTS,
    PRE_JOB_SETTINGS_READ_CATALOG: PRE_JOB_SETTINGS_READ_MANIFESTS,
    PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG: PRE_FITTED_POLYNOMIAL_INTEGRAL_MANIFESTS,
    PRE_FITTED_PAIR_CHOOSER_CATALOG: PRE_FITTED_PAIR_CHOOSER_MANIFESTS,
    PRE_FITTED_PAIR_INTERSECTIONS_CATALOG: PRE_FITTED_PAIR_INTERSECTIONS_MANIFESTS,
    PRE_FITTED_STUDY_ADOPTION_CATALOG: PRE_FITTED_STUDY_ADOPTION_MANIFESTS,
    PRE_FITTED_POLYNOMIAL_STUDY_CATALOG: PRE_FITTED_POLYNOMIAL_STUDY_MANIFESTS,
    PRE_NAMED_MODEL_ENDPOINTS_CATALOG: PRE_NAMED_MODEL_ENDPOINTS_MANIFESTS,
    PRE_RESULTS_WORKSPACE_GUIDES_CATALOG: PRE_RESULTS_WORKSPACE_GUIDES_MANIFESTS,
    PRE_WORKSPACE_CHOOSER_CATALOG: PRE_WORKSPACE_CHOOSER_MANIFESTS,
    PRE_M22_LIFETIME_CATALOG: PRE_M22_LIFETIME_MANIFESTS,
    PRE_M22_NATIVE_SAMPLE_CATALOG: PRE_M22_NATIVE_SAMPLE_MANIFESTS,
    PRE_CUMULATIVE_M17_M22_CATALOG: PRE_CUMULATIVE_M17_M22_MANIFESTS,
    PRE_ALGEBRA_OPERAND_HISTORY_CATALOG: PRE_ALGEBRA_OPERAND_HISTORY_MANIFESTS,
    PRE_FINITE_TERM_SELECTION_CATALOG: PRE_FINITE_TERM_SELECTION_MANIFESTS,
    PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG: PRE_MATH_GRAPH_PICK_VIEWPORT_MANIFESTS,
    PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG: PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_MANIFESTS,
    PRE_MATH_DOC_ALIAS169_CATALOG: PRE_MATH_DOC_ALIAS169_MANIFESTS,
    PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG: PRE_NATIVE3D_TRUSTED_OS_MEMORY_MANIFESTS,
    PRE_SCALAR_GUARDED_OPERATIONS_CATALOG: PRE_SCALAR_GUARDED_OPERATIONS_MANIFESTS,
    PRE_PREVIEW_SERIAL_F5DD_CATALOG: PRE_PREVIEW_SERIAL_F5DD_MANIFESTS,
    PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG: PRE_EXPRESSION_SOURCE_CUSTODY_MANIFESTS,
    PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG: PRE_WORKSPACE_WRITE_RECOVERY6386_MANIFESTS,
    PRE_SCALAR_AST_SUBTRACTION_CATALOG: PRE_SCALAR_AST_SUBTRACTION_MANIFESTS,
    PRE_MODULE_INVENTORY_F481_CATALOG: PRE_MODULE_INVENTORY_F481_MANIFESTS,
    PRE_PREVIEW_RELEASE_EAEF_CATALOG: PRE_PREVIEW_RELEASE_EAEF_MANIFESTS,
    PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG: PRE_PROJECT_SESSION_GUARDIAN1793_MANIFESTS,
    PRE_NAMESPACE_CSV_SESSION85E_CATALOG: PRE_NAMESPACE_CSV_SESSION85E_MANIFESTS,
    PRE_DATASET_PACKET02_30FB_CATALOG: PRE_DATASET_PACKET02_30FB_MANIFESTS,
    PRE_METADATA_OPENING_STATUS_C86_CATALOG: PRE_METADATA_OPENING_STATUS_C86_MANIFESTS,
    PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG: PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_MANIFESTS,
    PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG: PRE_FUNCTION_BROWSER_RECONCILIATION63_MANIFESTS,
    PRE_STUDY_ILLUSTRATED_HELP_CATALOG: PRE_STUDY_ILLUSTRATED_HELP_MANIFESTS,
    PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG: PRE_CURVEFIT_LEGEND_SAVE_GUARD_MANIFESTS,
    PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG: PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_MANIFESTS,
    PRE_RLC_ILLUSTRATED_HELP_CATALOG: PRE_RLC_ILLUSTRATED_HELP_MANIFESTS,
    PRE_NATIVE2D_STAR_MARKER_CATALOG: PRE_NATIVE2D_STAR_MARKER_MANIFESTS,
    PRE_FOURIER_ILLUSTRATED_HELP_CATALOG: PRE_FOURIER_ILLUSTRATED_HELP_MANIFESTS,
    PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG: PRE_BRIDGE_CATALOG_RETIREMENT_MANIFESTS,
    PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG: PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_MANIFESTS,
    PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG: PRE_FOREGROUND_WATCH_CAD_EAB_MANIFESTS,
    PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG: PRE_CSV_SINGLE_ACQUISITION_D54_MANIFESTS,
    PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG: PRE_SPECTROSCOPY_OWNER_137_141_144_07C_MANIFESTS,
    PRE_CATALOG_SAME_BUFFER_7B_CATALOG: PRE_CATALOG_SAME_BUFFER_7B_MANIFESTS,
    PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG: PRE_VIEWER_CATALOG_ICON_D0DF_MANIFESTS,
    PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG: PRE_ADOPTED_PREVIEW_RECEIPT_MANIFESTS,
    PRE_MATH_WORKSPACE_DIRTY_CATALOG: PRE_MATH_WORKSPACE_DIRTY_MANIFESTS,
    PRE_MATH_CALCULATION_CLOSE_CATALOG: PRE_MATH_CALCULATION_CLOSE_MANIFESTS,
    PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG: PRE_STORED_FOURIER_GRAPH_CURRENT_MANIFESTS,
    PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG: PRE_CANCELLED_PREVIEW_BRIDGE_MANIFESTS,
    PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG: PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_MANIFESTS,
    PRE_ORDERED_PLACEMENT_DAAA_CATALOG: PRE_ORDERED_PLACEMENT_DAAA_MANIFESTS,
    PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG: PRE_ADVISORY_CLOSE_FOREGROUND_MANIFESTS,
    PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG: PRE_SCIENTIFIC_READ_RESOURCE_LOADER_MANIFESTS,
    PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG: PRE_GROUP_READ_MOVE_AFTER_PREVIEW_MANIFESTS,
    PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG: PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_MANIFESTS,
    PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG: PRE_DISK_CACHE_UNLIMITED_DEFAULTS_MANIFESTS,
    PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG: PRE_STRUCTURAL_WORKER_OS_MEMORY_MANIFESTS,
    PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG: PRE_TABLE_PAGES_ON_GROUP_CLICK_MANIFESTS,
    PRE_GROUP_ROW_DRAG_CATALOG: PRE_GROUP_ROW_DRAG_MANIFESTS,
    PRE_DATASET_READ_BUDGET_CATALOG: PRE_DATASET_READ_BUDGET_MANIFESTS,
    PRE_BROWSER_SCIENTIFIC_READ_CATALOG: PRE_BROWSER_SCIENTIFIC_READ_MANIFESTS,
    PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG: PRE_FUNCTION_READINESS_DIAGNOSTIC_MANIFESTS,
    PRE_RETAINED_FUNCTION_GRAPH_CATALOG: PRE_RETAINED_FUNCTION_GRAPH_MANIFESTS,
    PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG: PRE_ALGEBRA_PUBLICATION_GUIDE_MANIFESTS,
    PRE_ALGEBRA_OPERAND_REVISION_CATALOG: PRE_ALGEBRA_OPERAND_REVISION_MANIFESTS,
    PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG: PRE_RETAINED_SCHEMA_SNAPSHOT_MANIFESTS,
    PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG: PRE_JOB05_POLYNOMIAL_EXECUTION_MANIFESTS,
    PRE_MATH_WORKSPACE_TRANSITION_CATALOG: PRE_MATH_WORKSPACE_TRANSITION_MANIFESTS,
    PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG: PRE_FUNCTION_VIEWER_LATEX_COPY_MANIFESTS,
    PRE_THYRATRON_CREATION_CATALOG: PRE_THYRATRON_CREATION_MANIFESTS,
    PRE_THYRATRON_CANVAS_CATALOG: PRE_THYRATRON_CANVAS_MANIFESTS,
    PRE_THYRATRON_FORMAL_CHART_CATALOG: PRE_THYRATRON_FORMAL_CHART_MANIFESTS,
    PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG: PRE_KOREN_PARAMETER_SENSITIVITY_MANIFESTS,
    PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG: PRE_RATIONAL_QUOTIENT_TRANSFER_MANIFESTS,
    PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG: PRE_RATIONAL_PARALLEL_TRANSFER_MANIFESTS,
    PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG: PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_MANIFESTS,
    PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG: PRE_PIECEWISE_DERIVATIVE_ALGEBRA_MANIFESTS,
    PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG: PRE_PIECEWISE_ORDINARY_DERIVATIVE_MANIFESTS,
    PRE_C111_LAYOUT_CATALOG: PRE_C111_LAYOUT_MANIFESTS,
    PRE_FINITE_HISTORICAL_ACTOR_CATALOG: PRE_FINITE_HISTORICAL_ACTOR_MANIFESTS,
    PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG: PRE_SERIES_HISTORICAL_UNIT_REPAIR_MANIFESTS,
    PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG: PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_MANIFESTS,
    PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG: PRE_RETAINED_POLYNOMIAL_TANGENTS_MANIFESTS,
    PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG: PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_MANIFESTS,
    PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG: PRE_FITTER_FUNCTION_READER_GUIDE_MANIFESTS,
    PRE_PYTHON_ARRAY_RANK_CATALOG: PRE_PYTHON_ARRAY_RANK_MANIFESTS,
    PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG: PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_MANIFESTS,
    PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG: PRE_ELECTRONICS_QUANTITY_UNITS_MANIFESTS,
    PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG: PRE_ALGEBRA_SAMPLE_LAYOUT_MANIFESTS,
    PRE_SCALE5000_PREVIEW_HANDLE_CATALOG: PRE_SCALE5000_PREVIEW_HANDLE_MANIFESTS,
    PRE_PYTHON_MASKED_COORDINATES_CATALOG: PRE_PYTHON_MASKED_COORDINATES_MANIFESTS,
    PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG: PRE_PHYSICAL_FUNCTION_GRAPHS_MANIFESTS,
    PRE_POINTWISE_EVALUATION_CATALOG: PRE_POINTWISE_EVALUATION_MANIFESTS,
    PRE_QUANTITY_SAMPLING_CATALOG: PRE_QUANTITY_SAMPLING_MANIFESTS,
    PRE_MIXED_POINTWISE_CATALOG: PRE_MIXED_POINTWISE_MANIFESTS,
    PRE_MATH_WORKSPACE_DECLARATION_CATALOG: PRE_MATH_WORKSPACE_DECLARATION_MANIFESTS,
    PRE_ACCEPTED_FIT_FUNCTION_CATALOG: PRE_ACCEPTED_FIT_FUNCTION_MANIFESTS,
    PRE_SPATIAL_ROLES_SI_CATALOG: PRE_SPATIAL_ROLES_SI_MANIFESTS,
    PRE_CSV_HEADER_VARIABLE_NAMES_CATALOG: PRE_CSV_HEADER_VARIABLE_NAMES_MANIFESTS,
    PRE_CURVE_SOURCE_ROLE_PROJECTION_CATALOG: PRE_CURVE_SOURCE_ROLE_PROJECTION_MANIFESTS,
    PRE_DATASET_NAMESPACE_DRAG_CATALOG: PRE_DATASET_NAMESPACE_DRAG_MANIFESTS,
    PRE_HMS_CSV_OWNER_CATALOG: PRE_HMS_CSV_OWNER_MANIFESTS,
    PRE_WORKSHEET_TABLE_SELECTION_CATALOG: PRE_WORKSHEET_TABLE_SELECTION_MANIFESTS,
    PRE_ALGEBRA_DEPENDENCY_SCAN_CATALOG: PRE_ALGEBRA_DEPENDENCY_SCAN_MANIFESTS,
    PRE_NATIVE3D_SCALAR_FONT_CATALOG: PRE_NATIVE3D_SCALAR_FONT_MANIFESTS,
    PRE_NATIVE3D_AXIS_UNICODE_CATALOG: PRE_NATIVE3D_AXIS_UNICODE_MANIFESTS,
    PRE_ALGEBRA_SCHEMA_REFERENCES_CATALOG: PRE_ALGEBRA_SCHEMA_REFERENCES_MANIFESTS,
    PRE_ALGEBRA_STEP_VIEWS_CATALOG: PRE_ALGEBRA_STEP_VIEWS_MANIFESTS,
    PRE_ALGEBRA_MANAGED_NOTEBOOK_CATALOG: PRE_ALGEBRA_MANAGED_NOTEBOOK_MANIFESTS,
    PRE_MATH_COMMAND_MAP_CATALOG: PRE_MATH_COMMAND_MAP_MANIFESTS,
    PRE_DATASET_XYZ_PREVIEW_CATALOG: PRE_DATASET_XYZ_PREVIEW_MANIFESTS,
    PRE_PLOT_V3_FIRST_SCENE_CATALOG: PRE_PLOT_V3_FIRST_SCENE_MANIFESTS,
    PRE_WELCH_VARIANT_GRAPHICS_CATALOG: PRE_WELCH_VARIANT_GRAPHICS_MANIFESTS,
    PRE_REGION_RASTER_DPI_CATALOG: PRE_REGION_RASTER_DPI_MANIFESTS,
    PRE_FITTER_CLOSE_SAVE_CATALOG: PRE_FITTER_CLOSE_SAVE_MANIFESTS,
    PRE_PLOT_AXIS_GLYPH_CATALOG: PRE_PLOT_AXIS_GLYPH_MANIFESTS,
    PRE_CANONICAL_GRID_VARIANT_CATALOG: PRE_CANONICAL_GRID_VARIANT_MANIFESTS,
    PRE_PORTABLE_GRAPH_EXPORT_CATALOG: PRE_PORTABLE_GRAPH_EXPORT_MANIFESTS,
    PRE_PLOTS_BASE_CONTEXT_CATALOG: PRE_PLOTS_BASE_CONTEXT_MANIFESTS,
    PRE_GENERIC_CSV_HEADERLESS_CATALOG: PRE_GENERIC_CSV_HEADERLESS_MANIFESTS,
    PRE_WORKBENCH_SAVED_VIEW_LAYERS_CATALOG: PRE_WORKBENCH_SAVED_VIEW_LAYERS_MANIFESTS,
    PRE_NATIVE3D_FIELD_ADMISSION_CATALOG: PRE_NATIVE3D_FIELD_ADMISSION_MANIFESTS,
    PRE_STUDIO_DATASET_BINDINGS_CATALOG: PRE_STUDIO_DATASET_BINDINGS_MANIFESTS,
    PRE_CIRCUIT_SWEEP_IDENTITIES_CATALOG: PRE_CIRCUIT_SWEEP_IDENTITIES_MANIFESTS,
    PRE_SECTION_PROFILE_REFRESH_CATALOG: PRE_SECTION_PROFILE_REFRESH_MANIFESTS,
    PRE_WORKSHEET_DRAFT_RECOVERY_CATALOG: PRE_WORKSHEET_DRAFT_RECOVERY_MANIFESTS,
    PRE_IMAGE_NAMED_HISTORY_CATALOG: PRE_IMAGE_NAMED_HISTORY_MANIFESTS,
    PRE_REGISTERED_FIT_WRITER_CATALOG: PRE_REGISTERED_FIT_WRITER_MANIFESTS,
    PRE_WORKSPACE_PROVIDER_OPEN_CATALOG: PRE_WORKSPACE_PROVIDER_OPEN_MANIFESTS,
    PRE_RATIONAL_POLE_SHAPE_CATALOG: PRE_RATIONAL_POLE_SHAPE_MANIFESTS,
    PRE_GRAPH_RERENDER_CATALOG: PRE_GRAPH_RERENDER_MANIFESTS,
    PRE_XAS_PUBLICATION_CATALOG: PRE_XAS_PUBLICATION_MANIFESTS,
    PRE_IR_RUNTIME_BINDINGS_CATALOG: PRE_IR_RUNTIME_BINDINGS_MANIFESTS,
    PRE_SPICE_OPTIONAL_DATASET_CATALOG: PRE_SPICE_OPTIONAL_DATASET_MANIFESTS,
    PRE_FFT_TEMPORAL_CONFIGURATION_CATALOG: PRE_FFT_TEMPORAL_CONFIGURATION_MANIFESTS,
    PRE_IR_WORKSPACE_FOCUS_CATALOG: PRE_IR_WORKSPACE_FOCUS_MANIFESTS,
    PRE_VIEWER_MANAGER_TITLE_WIDTH_CATALOG: PRE_VIEWER_MANAGER_TITLE_WIDTH_MANIFESTS,
    PRE_SPICE_SESSION_INPUTS_CATALOG: PRE_SPICE_SESSION_INPUTS_MANIFESTS,
    PRE_REPEATABLE_ROW_LIMITS_CATALOG: PRE_REPEATABLE_ROW_LIMITS_MANIFESTS,
    PRE_GROUPED_ROW_SELECTION_CATALOG: PRE_GROUPED_ROW_SELECTION_MANIFESTS,
    PRE_JOIN_RUN_PUBLICATION_CATALOG: PRE_JOIN_RUN_PUBLICATION_MANIFESTS,
    PRE_F1_SOURCE_CLOSURE_CATALOG: PRE_F1_SOURCE_CLOSURE_MANIFESTS,
    PRE_QUADRATIC_VIEWER_CATALOG: PRE_QUADRATIC_VIEWER_MANIFESTS,
    PRE_FORMAL_VARIATIONAL_CATALOG: PRE_FORMAL_VARIATIONAL_MANIFESTS,
    PRE_UML_DRAFT_STATUS_CATALOG: PRE_UML_DRAFT_STATUS_MANIFESTS,
    PRE_COMPACT_FUNCTION_HEADER_CATALOG: PRE_COMPACT_FUNCTION_HEADER_MANIFESTS,
    PRE_DECLARED_LEGENDRE_CATALOG: PRE_DECLARED_LEGENDRE_MANIFESTS,
    PRE_HISTORICAL_INSPECTION_CATALOG: PRE_HISTORICAL_INSPECTION_MANIFESTS,
    PRE_LAPLACE_PULSE_CATALOG: PRE_LAPLACE_PULSE_MANIFESTS,
    PRE_NATIVE_LEGEND_CATALOG: PRE_NATIVE_LEGEND_MANIFESTS,
    PRE_FOURIER_PROVIDER_CATALOG: PRE_FOURIER_PROVIDER_MANIFESTS,
    PRE_FORMULA_SNIPPET_CATALOG: PRE_FORMULA_SNIPPET_MANIFESTS,
    PRE_ARTICLE_INSERT_CATALOG: PRE_ARTICLE_INSERT_MANIFESTS,
    PRE_LAPLACE_PUBLIC_CATALOG: PRE_LAPLACE_PUBLIC_MANIFESTS,
    PRE_JOB05_VIEWER_UNIT_CATALOG: PRE_JOB05_VIEWER_UNIT_MANIFESTS,
    PRE_FOURIER_GRID_CATALOG: PRE_FOURIER_GRID_MANIFESTS,
    PRE_CRYSTAL_SOURCE_BINDING_CATALOG: PRE_CRYSTAL_SOURCE_BINDING_MANIFESTS,
    PRE_WARM_GRAPH_DISCOVERY_CATALOG: PRE_WARM_GRAPH_DISCOVERY_MANIFESTS,
    PRE_TRIG_ANGLE_UNITS_CATALOG: PRE_TRIG_ANGLE_UNITS_MANIFESTS,
    PRE_NATIVE3D_FIRST_STORE_CATALOG: PRE_NATIVE3D_FIRST_STORE_MANIFESTS,
    PRE_PLOT_FAILURE_RECEIPT_CATALOG: PRE_PLOT_FAILURE_RECEIPT_MANIFESTS,
    PRE_WORKSHEET_118_124_CATALOG: PRE_WORKSHEET_118_124_MANIFESTS,
    PRE_RUNTIME_CONTRACTS_CATALOG: PRE_RUNTIME_CONTRACTS_MANIFESTS,
    PRE_LIBRARY_STRUCTURE_CATALOG: PRE_LIBRARY_STRUCTURE_MANIFESTS,
    PRE_PROTECTED_HISTORY_CATALOG: PRE_PROTECTED_HISTORY_MANIFESTS,
    PRE_WORKSHEET_EM_CATALOG: PRE_WORKSHEET_EM_MANIFESTS,
    PRE_ANALYSIS_VIEWERS_CATALOG: PRE_ANALYSIS_VIEWERS_MANIFESTS,
    PRE_090_CATALOG: PRE_090_MANIFESTS,
    POLYNOMIAL_AUTHORITY_CATALOG: POLYNOMIAL_AUTHORITY_MANIFESTS,
    KOREN_SPLIT_INSPECTOR_CATALOG: {
        'function.koren_static_6bx7_v1': 'c0a8e459114d83eed0730a34a1382c142caf0656aadafc11d06efd33a87975d5',
    },
    KOREN_SHARED_INSPECTOR_CATALOG: KOREN_SHARED_INSPECTOR_MANIFESTS,
    NATIVE_LEGEND_CATALOG: NATIVE_LEGEND_MANIFESTS,
    APPLICATION_BEFORE_LEGEND_CATALOG: APPLICATION_BEFORE_LEGEND_MANIFESTS,
    PLANAR_PARENT_CATALOG: PLANAR_PARENT_MANIFESTS,
    LEGEND_PARENT_CATALOG: LEGEND_PARENT_MANIFESTS,
    PREVIOUS_APPLICATION_CATALOG: PREVIOUS_APPLICATION_MANIFESTS,
    X_LEVEL_PARENT_CATALOG: X_LEVEL_PARENT_MANIFESTS,
    APPLICATION_PACKET_CATALOG: APPLICATION_PACKET_MANIFESTS,
    MARKDOWN_RETAINED_CATALOG: MARKDOWN_RETAINED_MANIFESTS,
    E01_CATALOG: E01_MANIFESTS,
    C159_CATALOG: C159_MANIFESTS,
    C148_CATALOG: C148_MANIFESTS,
    C147_CATALOG: C147_MANIFESTS,
    C146_CATALOG: C146_MANIFESTS,
    C145_CATALOG: C145_MANIFESTS,
    C144_CATALOG: C144_MANIFESTS,
    C143_CATALOG: C143_MANIFESTS,
    C142_CATALOG: C142_MANIFESTS,
    C141_CATALOG: C141_MANIFESTS,
    C116_CATALOG: C116_MANIFESTS, C123_CATALOG: C123_MANIFESTS,
    C125_CATALOG: C125_MANIFESTS, C126_CATALOG: C126_MANIFESTS,
    C128_CATALOG: C128_MANIFESTS, C131_CATALOG: C131_MANIFESTS,
    C133_CATALOG: C133_MANIFESTS,
    C129_CATALOG: C129_MANIFESTS, C136_CATALOG: C136_MANIFESTS, C140_CATALOG: C140_MANIFESTS,
}
HOST_RENDERER_RUNTIME = [
    dict(path='/usr/lib/x86_64-linux-gnu/libatomic.so.1.2.0', size=30848,
         sha256='9558489f171274c220104894258f483055853ed8a23d4ff754c850ce55765aa2'),
    dict(path='/usr/lib/x86_64-linux-gnu/libblkid.so.1.1.0', size=396256,
         sha256='116b712c143ac68bb59f6d8e32ed8e05e0772c730a9ba55ec544dd28916af58c'),
    dict(path='/usr/lib/x86_64-linux-gnu/libdatrie.so.1.4.0', size=34736,
         sha256='ce632159af92e1d1ceec68652920c412fb105ea579c97c26896a29d1b876abde'),
    dict(path='/usr/lib/x86_64-linux-gnu/libfribidi.so.0.4.0', size=121064,
         sha256='bbd962bd1c3ac1c25dc983d2951962caf55acb46a80e33ef93e31392edd5a222'),
    dict(path='/usr/lib/x86_64-linux-gnu/libgio-2.0.so.0.8400.4', size=2051320,
         sha256='e810958d49398493c33795e0b5326bfcd54a984840899f0409024f2bab99cc80'),
    dict(path='/usr/lib/x86_64-linux-gnu/libglib-2.0.so.0.8400.4', size=1404320,
         sha256='b084b1bbf7423d056ad21d2ace1f9820942ae7c68381d2de1d6b2fb3d80f2ece'),
    dict(path='/usr/lib/x86_64-linux-gnu/libgmodule-2.0.so.0.8400.4', size=22584,
         sha256='e61fbc988c878cc12c122451904fa5094ce6dd2df389ce042f22fb5ead25b4bc'),
    dict(path='/usr/lib/x86_64-linux-gnu/libgobject-2.0.so.0.8400.4', size=403680,
         sha256='3b51ddf0bc62bf076b088e05de2518d3dd99a300f22d5b40e8f13eaaee473416'),
    dict(path='/usr/lib/x86_64-linux-gnu/libgraphite2.so.3.2.1', size=166048,
         sha256='5c4b17bdbd121d3c65f28c22d9c2a0504ca493d9e8fa7d7d31383c72237416b4'),
    dict(path='/usr/lib/x86_64-linux-gnu/libharfbuzz.so.0.61020.0', size=1310560,
         sha256='c0cc41333a8fc0c24428a61ba0af6380aabb1f0d91ac48c13ed743b06c8ccc87'),
    dict(path='/usr/lib/x86_64-linux-gnu/libmount.so.1.1.0', size=502512,
         sha256='1654d2cf948e3608cc0d38340807d4ddac1114315a3a77f7b274c4c859cb2181'),
    dict(path='/usr/lib/x86_64-linux-gnu/libpango-1.0.so.0.5600.3', size=458368,
         sha256='3aeb194a48f427b907d77986cc8b1d7a2f43f8dab6a91abb3fa0416d5b071132'),
    dict(path='/usr/lib/x86_64-linux-gnu/libpangocairo-1.0.so.0.5600.3', size=63456,
         sha256='cd9ea0195bea8dc358774b5c7d3b4ef345d0bfc34c69a76f4e9e6d6d17bc6a91'),
    dict(path='/usr/lib/x86_64-linux-gnu/libpangoft2-1.0.so.0.5600.3', size=116656,
         sha256='f0a0ac4128a21eaec63b8d9811ab670cdf1763abfcde5d2d6d4693ecc8c7af99'),
    dict(path='/usr/lib/x86_64-linux-gnu/libselinux.so.1', size=202984,
         sha256='5cb5293b4e7590463b94f7b23152d54807a6a2ccaf8cac9e343908c6692c086c'),
    dict(path='/usr/lib/x86_64-linux-gnu/libtbbmalloc.so.2.15', size=132880,
         sha256='ea248e68d1a4c77cc247b98372a5aec27018b3b25697b6fb8ce5e7297e0c1ef8'),
    dict(path='/usr/lib/x86_64-linux-gnu/libthai.so.0.3.1', size=41000,
         sha256='68da865e0efbc99eedc429f5e0c93a788cff55e85c0ecd37abc0279044a0cc32'),
]
KOREN_REQUEST = 'urn:gxtxt:mathematics:koren-static-6bx7-request:v1'
KOREN_REQUEST_PATH = 'core/mathematics/runtime/koren_static_6bx7_request_v1.schema.json'
KOREN_REQUEST_SHA256 = 'cae45d4c755b5c94c5f34fb72165960e88f18caa375bc9a9d39da7d0e2d9b31e'
FOURIER_REQUEST = 'urn:gxtxt:mathematics:retained-fourier-request:v1'
FOURIER_REQUEST_PATH = 'core/mathematics/runtime/retained_fourier_request_v1.schema.json'
FOURIER_REQUEST_SHA256 = '0ecd50fd2dc1d8f07f604174277da9e38f089390c7f7aba2e55f043ba2e30abc'
PHYSICAL_REQUEST = 'urn:gxtxt:mathematics:declared-physical-surface-request:v1'
PHYSICAL_REQUEST_PATH = 'core/mathematics/runtime/declared_physical_surface_request_v1.schema.json'
PHYSICAL_REQUEST_SHA256 = '5b87b85561cbacf1672f3fcfb63176e3a681944fe03cc39e4e20fc75405247c5'
RELEASE_ACTOR_PROFILES = {
    FINITE_PROVIDER: 'finite_dense_execution_profiles',
    SERIES_PROVIDER: 'series_execution_profiles',
    PIECEWISE_PROVIDER: 'piecewise_execution_profiles',
}
PLOT_NATIVE3D_POLICY = 'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json'
C116_PLOT_NATIVE3D_POLICY = (112711, '3cb379961fd351467c239c8f643b04de631b1330c115e0000202b4ed0790db68')
PRE_LEVEL_SCALE_PLOT_NATIVE3D_POLICY = (122539, 'e139b742ea5945d8c57b95924d12c05bde4a7abede716ea96c4c2d3f7a0fd940')
PRE_X_LEVEL_PLOT_NATIVE3D_POLICY = (122539, '425e529aa66ea98fb967e792cca3b7a2994cf61eee45508c854e57b3ce73ad0d')
PRE_LEGEND_PLOT_NATIVE3D_POLICY = (122541, '501da8e12184bf5ddc83a9bda4bec674faca4e7c5fef87a4e0fe297c33b2cc1b')
CURRENT_PLOT_NATIVE3D_POLICY = (122543, 'f55def5751372eb6263afb65a6d02be1c20ab522ef7977ea6f1538f5759a876f')
PIECEWISE_EVALUATOR = 'core/python/gxtxt_piecewise_evaluation_v1.py'
PRIOR_PIECEWISE_EVALUATOR = (5415, 'd07f0918e05023ec47073a9ff42c5dd213beccdae9f4616bf2cea992eca62324')
CURRENT_PIECEWISE_EVALUATOR = (5546, '3739fbb431750b82f6201a0cba56358abd04b318d8727959f105fea3ab8ea701')

SESSION_INSPECTION = 'core/tcl/session_inspection_api_v1.tcl'
SESSION_INSPECTION_RELEASES = {
    C126_CATALOG: (27451, '14522e3917769b7210d04396c63ee724932306441fcda4b794ca0b8aff10e47d'),
    C128_CATALOG: (27689, '4e90c84d839f8958421aa5c0c724cda6d1196bd1997e13ef87bf2c63b87569f7'),
    C131_CATALOG: (27751, '1869d85acc4483483b0d421f2733eaabe84fceb5c3c0c41e4eb6d8393a8c8043'),
    C133_CATALOG: (29995, 'cdea2a4589473defd78988e738523cf1e0afeba78365b0e8ca8d02cb2c5e58d8'),
}
SESSION_PERFORMANCE_TRANSITIONS = {
    'core/tcl/dataset_inspection_api_v1.tcl': (
        (49281, '3894d0aa06c4e2af7fd611db0b1cc550f99ba9063e13eab744fd2bf71c77bf39'),
        (49235, '848b3a8dcd466712d87b02ad73349260994d57eb5556bf28289fa44ed1c2ab4b')),
    'core/tcl/module_api_v1.tcl': (
        (345776, '0a7222e404f196db61d3282677e55e0da30d6bc38d51381c1b4983eca40a5457'),
        (345789, '275b39826838a78751b0055898d5b348f9f94f002157e9bc6b942b3c2bbbf490')),
    SESSION_INSPECTION: (
        (26604, 'd06d65362f9dbbb59772321705fb60f59006fb42064263eef738fad2217dad9d'),
        (29995, 'cdea2a4589473defd78988e738523cf1e0afeba78365b0e8ca8d02cb2c5e58d8')),
    'core/tcl/module_api_v1.script_bridge_policy.json': (
        (4602, '197435dd90684e56f182b8328f3a18bbe9a1df2bd1d1539a044a1c15ee9cbcae'),
        (4602, '19681130fb49494baafadbc7567dbbe8268a9b1bcbdce6d3ef002109e2a812a2')),
}

RESOURCE_CLI_TRANSITIONS = {
    'core/tcl/resource_management_api_v1.tcl': (
        (34594, 'bbd5842a66764fdf0afc666f32f3869d776f4170c7e977b6dfaf1f76922fdfb7'),
        (34594, 'df5bbd3a9379df2490c2ef9636b65af12210f4c3740c0af05c392f4732278275')),
    'core/tcl/resource_management_api_v1.script_bridge_policy.json': (
        (144008, 'dfec82eda3f287a60efe1b9615edf36d79a5853f8e95b0aef8ae1ae73a8028df'),
        (173957, 'ab0fdd4e05bf64dc1de7a81b797fb0a40ed0f739b0382197104158a7f39e06dc')),
    'core/tcl/scientific_execution_api_v1.script_bridge_policy.json': (
        (248469, '7dba9f3aeff1be99c895faf3fe8652198b83a3dd8606cf40ab9a409c44330af4'),
        (254510, '42787154397451b34711f9ac8e51f494ff9966b185a4a0b0ac165e44467da47f')),
}

REGISTERED_JOB_SNAPSHOT_TRANSITIONS = {
    'core/tcl/script_execution_api_v1.tcl': (
        (52773, '45f5a84a43a56aea0c64e4ebd6ea0f68507216bb709589dc4aaaa589670cdb9a'),
        (52808, '4550ade03b695291963a9b5fc86e5dff52e48de40bbbfdf6beb5b6dd29b84a20')),
    'core/tcl/script_execution_api_v1.script_bridge_policy.json': (
        (81805, '56be85c55408567f2c1bddd2fa984b232d8236633e2012a4679faf8c9dbc797d'),
        (91484, '87a60071a762549e915a29a810891b1f8f7e2d55a8771cfa1bc3938a31d78e03')),
    'core/tcl/script_library_host_v1.script_bridge_policy.json': (
        (35940, '37395bae08d758e9e6c4dbe60e72ae5744a77c93d538f0469b7f8c8613b95cd3'),
        (36386, 'd1245527708f47282244946f65d0d4df29ac2536e610f7e953605bb86ef9098b')),
}

SCOPED_PUBLICATION_TRANSITIONS = {
    'core/tcl/canonical_dataset_api_v2.tcl': (
        (67627, '3e76262ca4dd5eac11a175bd884e2cbcfea44ce4887c7bb6791b078f1207dbac'),
        (68897, '4f5a0ac9bc2687d831a3e374c552e9b5177bbcdc532a8b3297e62b6291389b9f')),
    'core/tcl/dataset_publication_api_v2.tcl': (
        (84584, '6f04d662377d15f3211fa61e41dad1c48d6dcb46a2c48d1f021cd0063206c218'),
        (84996, 'ba3533a42c1f08df096a1fa8b53fa0624984864d3e1b560f3abe93f051d564e9')),
    'core/tcl/dataset_scientific_profile_api_v1.tcl': (
        (24178, '5d9b70964a468eee3345b3c7179cdca446afddc9085ce163516145a31acedd71'),
        (24223, '688bf0c6b0806d02f9b3f53f185bc1476595bf09ce1ff930b190e69893f06365')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': (
        (13632, '2c0812a48fc000aa144a50806fe33d9192924b9678bcff838f045180ce84ebaf'),
        (15384, 'e8bbed09a164ab733b9b9a639738c63245d55125f645a4be6962ec3959077e79')),
    'core/tcl/dataset_publication_api_v2.script_bridge_policy.json': (
        (30025, 'df3d87ac97ab293ecde9443aa7ae9fbaba67973f7a73742a5c2b947c05687949'),
        (40089, 'bc82b22cd555c928fcdec8c457b57601afd94988b3d9da6e311650437f1cff9d')),
    'core/tcl/dataset_scientific_profile_api_v1.script_bridge_policy.json': (
        (24703, '13c08619fe30bdb9328d8c1bb2354e53d1b5b993094af2a3c86b60b287d753fc'),
        (36816, '2f4c050cb7b1921a2569dc9e5479eaf79ad5bc94e20e56b8ff220d9d1ee75292')),
    'core/tcl/script_parameter_dataset_v1.script_bridge_policy.json': (
        (16214, '6ef8b53e3f07d63f036812667b94fa89ffba4c16ca347df5a446e7c780876eb8'),
        (18800, '82777c5c8ee4fe30f875eef2b4722e75b2caf3de02297e244ff19b9ddc87b28a')),
}

TARGETED_DATASET_TRANSITIONS = {
    'core/tcl/canonical_dataset_api_v2.tcl': (
        (68897, '4f5a0ac9bc2687d831a3e374c552e9b5177bbcdc532a8b3297e62b6291389b9f'),
        (70413, 'd1c40770238eef6671c5f3ba762057a075e1f2a82960ec9bae3caf61a7e63538')),
    'core/tcl/dataset_catalog_events_v1.tcl': (
        (40422, '5b9550ba8a7d59e87d513243fe61f32d1ac16ffc8e5466a707316716678ebdac'),
        (40759, '10d8b75f72c84a35f3ee947bfcb341c9df8e3c4c917cc36c5f100633deb82618')),
    'core/tcl/dataset_metadata_api_v1.tcl': (
        (28808, '74cf83b7a569477e554167d8ffc6cbaf1a19471ad014c0c03f1e4cb57a86b721'),
        (28854, '6c852b5013a7b122bcc02a4b3114557ba00b9b41c3a6c5e69c94366d8a7824d4')),
    'core/tcl/dataset_publication_api_v2.tcl': (
        (84996, 'ba3533a42c1f08df096a1fa8b53fa0624984864d3e1b560f3abe93f051d564e9'),
        (84972, 'b15f20e1c54c8dc5406c4a2bb20f1c969a516e96f8d8abd1ef92722c470480f4')),
    'core/tcl/dataset_rename_api_v1.tcl': (
        (11894, '9de5f9a89dadd67e0967f100db26c3c592c5f146a6f0576646497d3caafdebe5'),
        (12483, 'd709e955755e7390fbd2c6becaedb17b1196e9d97499051107f5928674c1636f')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': (
        (59876, 'df121c1bf95e5b3ad34af8537e9b5111dd4adb3cc5ba81ea21502cd1936bcc98'),
        (59884, '8ba6fcf498dbe95554930b9d31cb442d734e0a372008c21fc0d8c514e8cd1cdf')),
    'core/tcl/module_api_v1.tcl': (
        (345789, '275b39826838a78751b0055898d5b348f9f94f002157e9bc6b942b3c2bbbf490'),
        (345819, 'f74f5c911414636e31aa7b6df7664a2d43af1883a91e144f6ba2cc09376dbdca')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': (
        (15384, 'e8bbed09a164ab733b9b9a639738c63245d55125f645a4be6962ec3959077e79'),
        (17184, '80683db7b354a65443e5be1c1e9288613aeefc3ec1133a54cf7f57a74b70adaa')),
    'core/tcl/dataset_publication_api_v2.script_bridge_policy.json': (
        (40089, 'bc82b22cd555c928fcdec8c457b57601afd94988b3d9da6e311650437f1cff9d'),
        (50457, '3265e23666be2f19718538837a10594535acc66f33d2de12f11b18bc24f75fde')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': (
        (26947, '45ec0281338af4a6cb27cdcaae5e5e502c6c2316b20cd88c1c662f8e1c27acb3'),
        (27965, '04a20a2a59bae60c96fcad8478175d45846c86c908d0c276e750e61a35106648')),
    'core/tcl/module_api_v1.script_bridge_policy.json': (
        (4602, '19681130fb49494baafadbc7567dbbe8268a9b1bcbdce6d3ef002109e2a812a2'),
        (4602, '39349b257d88e10684cb451bc9d5ac167b29e3d68a6337d2bbd4efdfbc9e4131')),
    'core/tcl/script_parameter_dataset_v1.script_bridge_policy.json': (
        (18800, '82777c5c8ee4fe30f875eef2b4722e75b2caf3de02297e244ff19b9ddc87b28a'),
        (21454, '4bfbd0eb13e1b99465c26737765df40c1113cafdd32765eab0c00150eb781e5a')),
}

PRODUCER_REGISTRY_TRANSITIONS = {
    'core/tcl/acquisition_handler_api_v1.tcl': (
        (161616, '12e596b346d813d8433a2de13846237bd085035a267b6c75af09472b91dabe59'),
        (161567, '2048f813e9a6056fcbffd4d1d3636e0c183eabb908b5efa113c19b0d9600552c')),
    'core/tcl/canonical_dataset_api_v2.tcl': (
        (70413, 'd1c40770238eef6671c5f3ba762057a075e1f2a82960ec9bae3caf61a7e63538'),
        (71565, '0a19c16c974242fec02efeb610941b4c17a096a00bead5da8833019be1f2e344')),
    'core/tcl/dataset_catalog_events_v1.tcl': (
        (40759, '10d8b75f72c84a35f3ee947bfcb341c9df8e3c4c917cc36c5f100633deb82618'),
        (41022, 'c656a69c39e49e177c52d8132bee58aee58a745a3b5d2aa513d9100637691dbe')),
    'core/tcl/dataset_file_publication_api_v1.tcl': (
        (18732, 'a6deca2a1dd92f1348d7b0f1247e99f237f5db63aa5577754ca59641837654dd'),
        (18747, 'bb263e4d46af41e16804fc6c45f90f1a88807ac83eed6f69729053495ad170d1')),
    'core/tcl/dataset_notes_api_v1.tcl': (
        (45300, '1189015c50935c4741161c425a9dda4dacf66daed10012a876b8797afadd2741'),
        (45757, '36a7a7e9670d3c173a24f6b47a30c6b195e4066586e63e8b4435109f25e951fa')),
    'core/tcl/dataset_publication_api_v1.tcl': (
        (14213, '3c2c95e702458126cd3b2df8f4fb5cb6bba5729304bcbfe706c64348567bd9eb'),
        (14228, '3b114b8d673f93e3036b69d724e2f701ceddc5c480f124b6fa6803d4d59b8b45')),
    'core/tcl/dataset_rename_api_v1.tcl': (
        (12483, 'd709e955755e7390fbd2c6becaedb17b1196e9d97499051107f5928674c1636f'),
        (13406, '5cb061ea9981a8144a041d92eaa90c7f68a7790b69e45a1bf53dcdc1e6de9877')),
    'core/tcl/dataset_variable_schema_api_v3.tcl': (
        (11730, 'ec6d9f5d48ed73111b3c0458a5f146bca139d05c8c1264bef2b399872dc7df83'),
        (11738, '9cba83b4cef16654a1d2ea43fbfceb7b66a847c0743d6e1aa3908753eeb6d164')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': (
        (17184, '80683db7b354a65443e5be1c1e9288613aeefc3ec1133a54cf7f57a74b70adaa'),
        (19032, 'b0fa17a892a4bc1cb0dbb77b85560240c8ad7a2c4df1a3c9d90d2c42145138a3')),
    'core/tcl/dataset_notes_api_v1.script_bridge_policy.json': (
        (1724, '82dbb25fdf45bc1495f666b2a03172b8e695ea7731f44d953bffd1ac2b8d73fe'),
        (2809, '2fc678e5e3c825ce87fba263abdd89b986dae6a21cef8630524c3936cfe9a395')),
}

PRIVATE_REGISTRY_TRANSITIONS = {
    'core/tcl/dataset_metadata_api_v1.tcl': (
        (28854, '6c852b5013a7b122bcc02a4b3114557ba00b9b41c3a6c5e69c94366d8a7824d4'),
        (29050, 'b015bf5bcb6b4ea3a8f8d692a75eb09aa931eb1ec1f44946cfb72efc89fbf1bb')),
    'core/tcl/dataset_publication_api_v2.tcl': (
        (84972, 'b15f20e1c54c8dc5406c4a2bb20f1c969a516e96f8d8abd1ef92722c470480f4'),
        (84979, 'c606466e15e95d23c273eca0b48b8d2d2f98755ea12de47c875d6dc32c755033')),
    'core/tcl/dataset_publication_api_v2.script_bridge_policy.json': (
        (50457, '3265e23666be2f19718538837a10594535acc66f33d2de12f11b18bc24f75fde'),
        (61129, 'a39e899b45cde7d1bbeea94f27c566b918b5b432d23b491bf31188dce7ae602a')),
    'core/tcl/script_parameter_dataset_v1.script_bridge_policy.json': (
        (21454, '4bfbd0eb13e1b99465c26737765df40c1113cafdd32765eab0c00150eb781e5a'),
        (24176, 'e689b711c725010f7deb3c025dc724964d5dd79072de7268aba5f70790a108d9')),
}

SCRIPT_CHOICE_TRANSITIONS = {
    'core/tcl/script_execution_api_v1.tcl': (
        (52808, '4550ade03b695291963a9b5fc86e5dff52e48de40bbbfdf6beb5b6dd29b84a20'),
        (53960, 'aeb015e46ea431b15c892d1140a7b969d6f0053d2856274a0921204ed78bd185'),
        (52808, '4550ade03b695291963a9b5fc86e5dff52e48de40bbbfdf6beb5b6dd29b84a20'),
        (53960, 'aeb015e46ea431b15c892d1140a7b969d6f0053d2856274a0921204ed78bd185')),
    'core/tcl/script_execution_api_v1.script_bridge_policy.json': (
        (91484, '87a60071a762549e915a29a810891b1f8f7e2d55a8771cfa1bc3938a31d78e03'),
        (101429, '387b8351436f4196e2d2b78be7f7b0c861d2474a8ce7b62cdb7edaca42d5d175'),
        (91484, '87a60071a762549e915a29a810891b1f8f7e2d55a8771cfa1bc3938a31d78e03'),
        (101429, '387b8351436f4196e2d2b78be7f7b0c861d2474a8ce7b62cdb7edaca42d5d175')),
    'core/tcl/script_library_host_v1.script_bridge_policy.json': (
        (36386, 'd1245527708f47282244946f65d0d4df29ac2536e610f7e953605bb86ef9098b'),
        (36844, '0c9e87e3410c86b6fefb1485a6a6c73a4d490150efd503fd2cb90f2284980fc5'),
        (48952, '6b62ad6627c091fd4d96270a30cb685923d8ca52903a6a56d0dd38cac0902059'),
        (49497, 'faecc79a9f39a580bffd359989591060689da3becaf5849f1072a188f24ddfa4')),
}

READ_CAPACITY_TRANSITIONS = {
    'core/tcl/mathematical_worker_v1.tcl': (
        (41306, '018d33d22b9fdc7af9dd2c6cb719fe49aaa6f2c53c6739c0cef0f3d8410d29df'),
        (41306, '5d80337a708df445add973208a4a3dfbb10dee61625401536c0742b24eaa8952')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': (
        (390270, '88f8ce4152bab374a09ff06d73ace6491353a71b324101169f475f2bcc0fc503'),
        (428217, 'd7afecb968902f96a84a273008ff1c8e5274d0f750e9d1ccf94f6e7284634732')),
}

PACKET_TRANSITIONS = {
    'core/mathematics/ast_function_inspection_v1.py': (
        (13310, 'e366c508287b1306db2edc3133b6ce77c5121c87533531226e5433e603f620e4'), (
            (12661, '232f9ea3c9335522916afbda3a145bd3a201ab132849169448a1a119e573bf83'),
            (13310, 'e366c508287b1306db2edc3133b6ce77c5121c87533531226e5433e603f620e4'),
        )),
    'core/python/gxtxt_function_execution_v1.py': (
        (29094, '609ded85705416d135d6c2a33dd35f6b855451e146d669df3bd4605ff7de395b'), (
            (17511, 'dd4b97a807f31fa5d437f6ae5d2c6b313172762c8878af4d79fb4eff55f395fd'),
            (19297, 'ab420bfab03e89f0c8d0a284e067f69a4ee20c6aa9f60232891ab3f7d4cbc54c'),
            (19388, 'bf168bca0e56541b0ac04766be70d0a3f557e08ed4f645f8dc25568ef1b7ed13'),
            (19492, '7bd182e55dda4ab266fbc5051377f2f99f2668130bfc9053df08b67304767be6'),
            (20017, 'f6c270f0cc183de36877bbefb3eb11577e80d4dd6c8b60a5e6a5ec5a68079ed8'),
            (20184, 'f256660d80b73ce7b6702e757a6d2fc92a6a935000c24d0bfa28020989ccc154'),
            (22652, '6de0f18c5f3aade1ffb98d1185eed5db49ba07eee6bc8db9b4ed1a3f97988919'),
            (24566, 'e497104ea9f0936d34117ce5769f3a51391b1030d7d1011db486d60db43ea974'),
            (26213, '824a75fc77624580ec11f88f5bd2109723b455c786f13f8120d1aae2337617bf'),
            (27265, '98e5e32aa20081e13a71e53061ce071872ac5780fca77c43f635273bdc418349'),
            (28565, '0c44a14e1bfcdfd7de3b6e023f2d444f8a6bbfd2aad237029065b67ffa84d961'),
            (28817, 'b1b0efd3c153bc3a45fc0cc015cf993446f097f1c75598141646cce1f2d87307'),
            (29094, '609ded85705416d135d6c2a33dd35f6b855451e146d669df3bd4605ff7de395b'),
        )),
    'core/python/gxtxt_function_layout_worker_v1.py': (
        (10559, '1be78287a36f205daa3849a79ab1002a6033a66c2d508f3c347993a1e5f122b8'), (
            (3640, '14f53cf487a7113487fa4e54459f6512766d7a9ca2af02daa784affcd0f6899d'),
            (3640, '278f4b004bcc923f06e225d1b00a9bfbd00ce27fdc7fc4974145f04b4a2bffab'),
            (4976, '591ff1de979641e27181c71a261de27246aca952e488659ccdb2b14dec90d4a2'),
            (5629, 'b59dd1f9338a7fa561019fd935253caa4f4050614f6bc8287bffed40d846c61a'),
            (5758, 'ace58eaf00bf85de5d85665126cddd71598970b4d5712cae2c0eaf98fc542eac'),
            (5990, '596c22c0309038053765d5b17fb8bb0860e817696baf3d50b60f1a1caf64330a'),
            (6115, 'dc88fc89988610781448a0c6f9515779483bd9e097682d5667f5cbaa477d47c9'),
            (7332, '83b4bf8f80aafef66704dfced20946e58d1b5b2b052a0716cdd2e284f3e0b330'),
            (7568, '1059509c9a892b5cf0b16ad6cef8aaadf94699b88e63ac8001810b929e3dfa46'),
            (10240, '6852b09bb1c0228bfdbb47fcd6d82ae16d324927fe253c16d47ce57f51537b4c'),
            (10559, '1be78287a36f205daa3849a79ab1002a6033a66c2d508f3c347993a1e5f122b8'),
        )),
    'core/python/gxtxt_function_object_host_v1.py': (
        (32245, 'c11e683c0a2113949bd29062804fa514e62024d23e51233e5e02f5032360f1af'), (
            (9206, '4e994f7c932adea6196c17433cff3ae67dd310143aa8fded6946d8f508faa091'),
            (15244, '45c478e086f19eb7f2293d15caacf0aafc4661cc91e497c3ae03031fcc14b881'),
            (19968, 'f0999ffaa6c4e9b01a8e541d63eba071be4834b5eea00287fd854cda08b0d536'),
            (21726, '2ee1ac39c15b62d3b17bd9f4e9a9f56f23b4268f464b27da9858cdf3a53524fb'),
            (21817, '8d42648b7d36f7533c02bdede123dfa523f78a051badfb1ef1e1cde2b203118f'),
            (24137, '566c109e0c9911f2d1d29d4cc22a76f381c4472d5f84bf2e4140562e2d119024'),
            (24428, 'ddf675b84d0e1045c14e84f676154bf9f6661410760712c51693588decfc624c'),
            (24710, 'a27f024286efde5fddf946eb40b55de8fe9b1f7074199efd1ca6125f54fe5ce5'),
            (25881, 'd53ee088d03c536a0ffc6dd2593700301ff8f8d3b9b6e20c3145b7797f308ac0'),
            (29951, 'c202e0eec951613d448c46b8dfd186e1f3bf373ae1d46c30ead47fd8a11e520e'),
            (30255, 'fe770415f9091e1162329b9773480f5e5ac65fc241f75c969d7171aa73461741'),
            (30954, '26ade2d91c8bed878631fdce1b7fdb47cc06f484ca1653136a66bde79ab4f4d4'),
            (31069, 'c8a06cf9350c3165d5fcece2dd4ef2c52811d8adaa7c590e3d79c01abe92a542'),
            (31423, '2988e39d502223a9cb2c6960eae7953fb55703691d8ebc33bf81305522e4e122'),
            (31473, 'f8afcd9bcf1ac83656717949423e0e866215041cf8ef6241e2b38eb18d0fe3de'),
            (31644, '30b7a24496b11a4061b47ff0f682a132a8bb07cdfe722f7d2743e6700ce4a597'),
            (31839, 'e5c65add5f7032eaffb95119a4d2fed54fc3bf8d8f44635acfe9d3f336b37ee6'),
            (31865, '582f2d847105a33427082d8bf3e6e224331c21faca6a40b170bd51fd49335dae'),
            (32245, 'c11e683c0a2113949bd29062804fa514e62024d23e51233e5e02f5032360f1af'),
        )),
    'core/python/gxtxt_installed_provider_context_v1.py': (
        (13861, 'c72e9de08ff903cde3f1c0d7fdec5d7db6012da43423332bc1e7e9e0b1a875c6'), (
            (9346, 'a749177e5bb6095ed4372a46fc3bcc1b4e73b740f4ab8d400f109732b8e70391'),
            (12639, '943b9677da916543b8b2b92cd258f8929fd4b9a5b701c91ec73fb6e5f4a57c92'),
            (12749, '1b45374cbfb300b7ea7a3d3196e9e7427c2abed5078718e6e520fcb3e422bb11'),
            (12932, '18865ffb49bc8cddadd1ec499b8876ee54c59ee4553a2ad8aa0c4abd26c53360'),
            (13700, '9c7e3e309d5858a13720ef624805dbc014f6cb90a686e2c8604b6990e9f9c6b4'),
            (13725, '405d96409bd0c290d16a7d5108316867cea84833af688d5cc207efe0decdb7c7'),
            (13767, '5da79fc7498245b67d6fb3eebad0b3bf5ae380946237272d7ba1724690af5f8d'),
            (13829, '3450c6d41efe4facf30c1f3974bf36c62acf93a96903a522a09b096de34d0d39'),
            (13861, 'c72e9de08ff903cde3f1c0d7fdec5d7db6012da43423332bc1e7e9e0b1a875c6'),
        )),
    'core/python/gxtxt_koren_static_host_v1.py': (
        (12797, '1f688091164ced915af7b1c543e19c6181991368f5b2c77a7526276c49a030d1'), (
            (11577, 'a83c968b40b2e73ad31679255d477a4b7c42bdaeb55c99e2f4d55756d2dcb1e6'),
            (12797, '1f688091164ced915af7b1c543e19c6181991368f5b2c77a7526276c49a030d1'),
        )),
    'core/python/gxtxt_mathematical_worker_v1.py': (
        (28979, '08433570a04996150eb8c582cefe436a5af59efbf9b41779183d72644e7824e6'), (
            (23434, '05ccf58f6de6e4ca2ebfc05eb352e18742e5849a120de01bf74cff6ed9146ba7'),
            (28216, '1e7f7f0883c2cdc7ed8084df40c4bab7518ddee5d61b61707e3ca35b708ea249'),
            (28306, '2faf42275afa9d2e26fc5a71cea2ab930654347c9f0e8759062ce921ab90e9d2'),
            (28403, 'c638538f1f0aecc8069690faf0217a1c7cba9685578979072265ed36abb9fb89'),
            (28497, 'c1a58a4647977c60850aee7501cccee0306c56491296d5720d0149930a752eb1'),
            (28738, '7994da2c24c6c783806a9a517cc83785613896c14e31451e2f1cd0d48d76fcdf'),
            (28979, '08433570a04996150eb8c582cefe436a5af59efbf9b41779183d72644e7824e6'),
        )),
    'core/script_bindings/mathematical_model_provider.py': (
        (28369, '36a8461e2dce8612f8f97d81cff5d3faa84c8afd63c9a0b6e943b83756904af5'), (
            (21091, '61d00b50714b9c8d2244875735e5faf03386b2e9bfd7bed3f4bdb7d474420e24'),
            (22710, 'd1b3b59fc164dea0498b675832a632e7e61bd1821d7d42e6ba0a90379d03b143'),
            (24675, 'ee6e75b776476659967eea68cbfd0025c6c0671eab51e2ce7aa1b453cb74bcb0'),
            (24857, '66253385561e4c2ee9ad1ca41027e3eaf3ab1de99e4a1062bfc19de1ce1a857d'),
            (25945, '026cb1850ff048ab23618a56b9b773502c3b67948a76264e7591fb051dff32b2'),
            (27403, 'ddb245e6ae98700c39c58e5175d572e046df8b3530220bb18c8ffac9ae5eedf7'),
            (28369, '36a8461e2dce8612f8f97d81cff5d3faa84c8afd63c9a0b6e943b83756904af5'),
        )),
    'core/tcl/dataset_scientific_read_gui_v1.script_bridge_policy.json': (
        (184722, '2c282bd7b8f16651dcc049f9d954f227718707737fbc0d1d833d390e2a89174a'), (
            (81127, '6f6bbc1758ab32a6bbbacb9148abeb11649b350dc893de96880a858ac49776a9'),
            (114880, 'e1800356af122c13efaec300dd2984f362a4cf3fd982acdc388e78c3d48aa9b3'),
            (149049, 'f5941839bcc0baa491ff40508236ee1add9f72799068f6df6ae4f73c7a11a54f'),
            (184722, '2c282bd7b8f16651dcc049f9d954f227718707737fbc0d1d833d390e2a89174a'),
        )),
    'core/tcl/dataset_scientific_read_gui_v1.tcl': (
        (36822, '3c201ce66a5d7f2a4e74b4ce2a514a9c65afbf7663e2a48cb8a922245fe622e6'), (
            (35545, '845b6e86ea195c323432ce9661d0a56f149aa2fbcf22214e9e977dbe1f1d0cd2'),
            (36134, '040cdeb0c31ea8e2234573974c86a7470fea438e4c4d98081cf49bc000bdfaf2'),
            (36428, '809ee4c63e68a04e7838f041ae3e46406f1f4fc3347b343a12591261d1424355'),
            (36626, '76e8483d01a8bf5c80046e1e8b7c78fab21adc5260689f35a0afd9a58a0c6ee4'),
            (36822, '3c201ce66a5d7f2a4e74b4ce2a514a9c65afbf7663e2a48cb8a922245fe622e6'),
        )),
    'core/tcl/mathematical_canvas_v1.tcl': (
        (33386, '0e6c27adc1bc54b2641c76c05b6ccc80ce52148aacdba578a2d8258e92d449f1'), (
            (32129, '1d9210b41f6d7fa8d8fc17fc23ff4b321641a43cfeac2494fd776e803ade14fa'),
            (32810, 'f0f275c37ad231ce2e7f2c88a89cc71ece60e05ff8aa948ea120464800137192'),
            (32963, 'bbfb77b68cc32976c6ec884e1d9628048b4900c14c370e85d07d99eab42f2c33'),
            (33386, '0e6c27adc1bc54b2641c76c05b6ccc80ce52148aacdba578a2d8258e92d449f1'),
        )),
    'core/tcl/mathematical_function_gui_v1.tcl': (
        (36993, '6685d8f77d89c7ecb235f46cd2c503cd173b8ff0c8286cd68a89d566fa74578e'), (
            (33086, '88496d2e38f7024f342ef285af339f94c0335c1da882674588120f7350ea0873'),
            (33129, '0bf6cd7c6540d9c9cc5496438bea7a88a541ab42ca3ccf203fa5f1260067f383'),
            (35930, '99906974f1d238f2f29a81e4cf87f663983b78930ba293655f46390467933004'),
            (36314, '9da58c445f3daa7f0446b539867dff1ba99b891cce42e5f061c06b14f74f9762'),
            (36971, '75e46784780244f7ec14d74e5e1c8254a7ab48b6f09ede4127ccf1204441d89e'),
            (36993, '6685d8f77d89c7ecb235f46cd2c503cd173b8ff0c8286cd68a89d566fa74578e'),
        )),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': (
        (131302, '8bf0f6f07c41dd8c8111fa6fdfdd5a6beafea91b635a9bcc7805998858cef952'), (
            (48306, 'c06efdbc3086f907f99986945878753bc2f6122f65016b285f7821bf934c3218'),
            (54244, 'da72b9d61233a2e3476369c45968a9b9ee50a13accb37b0990fc43bb2e17cf6c'),
            (57887, 'a4cf7a5943cff269c89ee71754562a4fc0ef074e0a2fd0905b96ace31b4669d8'),
            (79827, '387634660900baa1884522eb01ded88aa0fb4df3add8530c2d2fb95c39af6dc3'),
            (100357, '8827d191324593c59f9e148dbf573dc75dbe1e03809969d8e0f3931ac6252be9'),
            (121145, 'a4d9c400eefed6946b0ac4981017d1c3258e126fb91297f7c3de640933702d3e'),
            (125362, '2d3a2cf499b7eff715a69e74faedca6c9fb4ae78c846d3a050520d7d84eb1472'),
            (128296, '55520fb824a33aacef0ab18510e62d296143c6e8f049cdda354002422548a5ad'),
            (131302, '8bf0f6f07c41dd8c8111fa6fdfdd5a6beafea91b635a9bcc7805998858cef952'),
        )),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': (
        (390270, '88f8ce4152bab374a09ff06d73ace6491353a71b324101169f475f2bcc0fc503'), (
            (94080, '14ea9effeac977a0916b8672b5a34d2a80e391a1610f84951384437fcd7607d0'),
            (129400, '0a092514a96ebf53f91aa5af6aa69614c257bd8c76e0091b08ba44e99ae6631f'),
            (165248, '3f29ae27c70459793a2749149841a763678c42c3fae2341178db817111f8f9e3'),
            (169080, 'd79df0a65dac08b679b31358a99c2c5bbc82a23e5fc46d65a65b40143cfe5ea9'),
            (201723, '97ddace8e3edc53e0d2c8d9e9190e8cf4873b932d77a89062f1033299a519d60'),
            (239178, 'a8beaea4fb666a36c1944dc4da56f7bda95a6de9e62ab87fcc6bf0d93ca9fe38'),
            (273589, '39ee261cdeaf45efc2565b33f8ccc470c7f63fa13311f61c4c2b24ceb09b2473'),
            (308884, 'fe9e71230af52f0a534a207a859362eb127c6c65bd74babbc4125c4e386eac72'),
            (312908, '1083c55dd519960157744c800dcce4fb1988054fd7e72500273baf754b119226'),
            (349087, '1110ce7d3fc8e9d04484176f6d7288dc980cbbfb118a3b047b78bbc8bc7f321b'),
            (353207, 'f83c8c959a30b216d7a5e98543381fcfee9de78083d94bb089fde75c9f31712c'),
            (390270, '88f8ce4152bab374a09ff06d73ace6491353a71b324101169f475f2bcc0fc503'),
        )),
    'core/tcl/mathematical_worker_v1.tcl': (
        (41306, '018d33d22b9fdc7af9dd2c6cb719fe49aaa6f2c53c6739c0cef0f3d8410d29df'), (
            (35026, '2b8b0e8e4ff08f887e58848bd375fed0989f6d1b6ee75b3121f23a9955850619'),
            (40391, '17264ba5d8e72088e17be9cb81129726c206be7d8d87d8bd4567f1793a543ef6'),
            (40439, '720678c2f1eccff6aa982fa5180822ebb21beba5f1f1b9e4a12aef8d1dfa6741'),
            (40588, '52b90d742396f01bfe6fbc1d1b4c11949062caa4e2e5d4c8d16bfdaaba46f028'),
            (40614, 'a9fa2952d3c633c191ec428a64cc7131fd75adae5aef763531c839bc9cc9d856'),
            (40791, '76dc0ce80bd6b0583f53e74809d98b4a1e6567fc44143221555603dca6a27a67'),
            (40956, '449e6db1c60c3debbb169dc097ef2240ca875acc78086d2b7c44da55dd95319c'),
            (41129, 'e59d31340d023ca5cb88b1fdc667529015351c1396e30cdd3290967c0c103033'),
            (41306, '018d33d22b9fdc7af9dd2c6cb719fe49aaa6f2c53c6739c0cef0f3d8410d29df'),
        )),
    'core/tcl/native2d_preview_v1.tcl': (
        (18532, '937abfaba3e1588eaf35423fe5da7b1052d513558ae34dec9eb3cd81426b9013'), (
            (17380, '96305efa0116a84015db01dd04ce9acae7e941270fa3489673ca674743f33383'),
            (18532, '937abfaba3e1588eaf35423fe5da7b1052d513558ae34dec9eb3cd81426b9013'),
        )),
    'core/tcl/script_library_host_v1.tcl': (
        (106661, '3a1465397735bcfc31cd5780fb5a21bbc973b8a8ff15815b676a8b50843deb03'), (
            (106378, '52a19454499c15cdea594c785877fe7bc11e040e610f5dd63975b612a2955c9d'),
            (106661, '3a1465397735bcfc31cd5780fb5a21bbc973b8a8ff15815b676a8b50843deb03'),
        )),
    'core/tcl/viewer_development_api_v1.script_bridge_policy.json': (
        (258717, '7c364089cc69bfe504349b6aa0099dddb88be100b9cf21a4c3030b5b894ab344'), (
            (201026, '341609a0807819d08223e32de075fa3339c6e8c36b744dd46c44b1b72abb7d35'),
            (258717, '7c364089cc69bfe504349b6aa0099dddb88be100b9cf21a4c3030b5b894ab344'),
        )),
    'core/tcl/viewer_development_api_v1.tcl': (
        (85962, '6c8a7a51874d1c33cf41e9670945bd1cb597a02ff7ca1788a4f340fc3bfe97b8'), (
            (85382, 'abc2f0c8f3ac72e465a961860d0922df8b1cc42062a17461b46f61914c8756e5'),
            (85962, '6c8a7a51874d1c33cf41e9670945bd1cb597a02ff7ca1788a4f340fc3bfe97b8'),
        )),
    'core/tcl/workspace_scientific_codecs_v1.tcl': (
        (40732, 'c0ca42167538809fe117bdfec6471df534163b6ac89cbdc756ba62cdeb120daf'), (
            (40722, 'b6e8113eb1b3f1c04e2c56600ced5b0cec26c034e2d3af2f02414610f97eaad8'),
            (40732, 'c0ca42167538809fe117bdfec6471df534163b6ac89cbdc756ba62cdeb120daf'),
        )),
    'plugins/modules/math.numeric/NUMERIC_API_v1.md': (
        (196479, 'd2a7a579461f3027704e9d6e6bb99b7c0ef49f835bc4be24ebdd5f4fb1de2583'), (
            (191090, '6352ade173c0ed56c99a5f7e6c8c915ac024bd9e3582807e3b86dace2a5cab47'),
            (193152, 'fc4e6e557e303394f77acbba01925299e2d7aaa9ad0330493149513b30063a46'),
            (193569, '5132ed6dac8ce2926a017aef0666556254d5b205572df0e8b17e3da7570e9800'),
            (194608, 'cc2207392a27fd8a59b2f1642b30c29472551da413d2781dedb9823ff08f3e11'),
            (195794, '13aee319dcc90dbbe962a2521348626d9632fdd7261c71b0230d52274b5dc475'),
            (196479, 'd2a7a579461f3027704e9d6e6bb99b7c0ef49f835bc4be24ebdd5f4fb1de2583'),
        )),
    'plugins/modules/math.numeric/SHA256SUMS': (
        (14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182'), (
            (13527, '03f852e2aacfd5af7ac28d90e13a4da7a7c26f1bd24678f9e20d6db3f1cbc51c'),
            (13527, '1448538994447158c3d1c80ece8c3e586396b07fe75db709a3da311747ec90bc'),
            (13527, '39fe5ec9803f2dd200dbcc6d1b3da88d506c5564395abcfa55a5e3fd11f312e0'),
            (13643, '37a4c24f3b21b0a5da97a1034094b70faf3a62fe7d7acc8acd91d1e13143fb31'),
            (13643, '5238d40175cb17a9218fb228719d0f59dee1c2940be088f7dfcc41d83440348d'),
            (13870, '03320d926d95111d476af2f96eef9bb2781f4b8b9b47c60238e25ec96d8fb077'),
            (13870, '3d076c61549a908d8f62bc6601b587098666eb90929f4ec36c967155a9c2b530'),
            (13870, '92d7984a88fa16b574ec65d97a72ef46bdc54a1ae564ba2dab25a3980ac4b5af'),
            (14086, '02a3d6e0dda2c62031bfee41ad60bd2dacfa9a838d7e19075737cc63b3629fa2'),
            (14199, 'b3a66c0cf19cda7fd454c3bf88c3405eabb62ee61e26cb235df51d759ac07cc5'),
            (14312, '727e8a4e6bd8a8acbb6fdd6373a06ad65f62191a1c20b93343ea1495a7009e95'),
            (14312, '81c9286460b17d2f5f827e8b165072f4f7963a382dd40f9ab63c534ee05098d3'),
            (14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182'),
            (14312, 'd67167ecd27aba6b120fea387bccb4d02d8025060d7611d9986bd4100395a900'),
        )),
    'plugins/modules/math.numeric/SHA256SUMS.txt': (
        (14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182'), (
            (13527, '03f852e2aacfd5af7ac28d90e13a4da7a7c26f1bd24678f9e20d6db3f1cbc51c'),
            (13527, '1448538994447158c3d1c80ece8c3e586396b07fe75db709a3da311747ec90bc'),
            (13527, '39fe5ec9803f2dd200dbcc6d1b3da88d506c5564395abcfa55a5e3fd11f312e0'),
            (13643, '37a4c24f3b21b0a5da97a1034094b70faf3a62fe7d7acc8acd91d1e13143fb31'),
            (13643, '5238d40175cb17a9218fb228719d0f59dee1c2940be088f7dfcc41d83440348d'),
            (13870, '03320d926d95111d476af2f96eef9bb2781f4b8b9b47c60238e25ec96d8fb077'),
            (13870, '3d076c61549a908d8f62bc6601b587098666eb90929f4ec36c967155a9c2b530'),
            (13870, '92d7984a88fa16b574ec65d97a72ef46bdc54a1ae564ba2dab25a3980ac4b5af'),
            (14086, '02a3d6e0dda2c62031bfee41ad60bd2dacfa9a838d7e19075737cc63b3629fa2'),
            (14199, 'b3a66c0cf19cda7fd454c3bf88c3405eabb62ee61e26cb235df51d759ac07cc5'),
            (14312, '727e8a4e6bd8a8acbb6fdd6373a06ad65f62191a1c20b93343ea1495a7009e95'),
            (14312, '81c9286460b17d2f5f827e8b165072f4f7963a382dd40f9ab63c534ee05098d3'),
            (14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182'),
            (14312, 'd67167ecd27aba6b120fea387bccb4d02d8025060d7611d9986bd4100395a900'),
        )),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': (
        (22924, '1f299a68107d1f904d84a4d87eeb02e621e78928167995d95ca2e1c077b5a756'), (
            (12962, 'eaaad1b4c12d9bbc0503dda2620ed3130e96ac1d83606fb82e98ab61791f04b2'),
            (14044, '9189a22da9bcd1a64bde4e0c54ead38c157453c4c70beeb31a5f4a19fee679d3'),
            (15158, '846c1524dc0393daae3f943dc1f0bbc9a6a77261f56d1e05cebb557f6c7fd8d1'),
            (16304, '6c9af63d67a1f9c8e0894a7f21a9fa899139b592bbef48512be294753e4852d8'),
            (17482, 'ceffc452ebf2bbbb3f34c2aab5984c35971f21a2e5f58755a6eac7bf16ed5b72'),
            (18692, '9ec084bc7ddc27d10fc912f01456c91f3453bd3b7c572c28b80f22e9c1eb15d0'),
            (19934, 'a12628d0a22d3c8ce34b1bdce39a44a4e558a736af422a244a6f66880318ddcd'),
            (21208, '194676614dbb5494670100467298123fdb34c3dfb004907db3572f51cc165421'),
            (22924, '1f299a68107d1f904d84a4d87eeb02e621e78928167995d95ca2e1c077b5a756'),
        )),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': (
        (47468, '2df5a7a8b005b177d8cf7fc819a3ff959058d42d268362977e0d2c2cd2ac0d68'), (
            (23993, 'ca0d746acc822bf0344a93787817a81680d1d1be710f6558e75f4be9517eff85'),
            (26698, '5b85941521b37b92c159c01b7462a2470dea7c000ed25c4dd7dff104e9facc9b'),
            (29483, '5a529845a5591ec650668410e73a720ea6953f8e46d33a4acee081d0f3849b38'),
            (32348, '0472315a74e8e43765cead94a44de256b057ca0fd7ae8a51d5729754d09c9a54'),
            (35293, 'fda754f5d328915a0ad2d9969f04f7123e2568dc8b4731c6e00054259957bf36'),
            (38318, 'e24230e69b806ab873c6eedbe39bda5e71bdadde950f437b5291e7752af7fb26'),
            (41423, 'a04028824379051f0a5aa9ccbf755721a080f2a4431d75aaef08af8157115a02'),
            (44608, '2cf938aa3867edfc78b454ff479ec2d4d073f1372ea530372b746aec7f4fd4db'),
            (47468, '2df5a7a8b005b177d8cf7fc819a3ff959058d42d268362977e0d2c2cd2ac0d68'),
        )),
    'plugins/modules/math.numeric/api/script_bridge_binding.py': (
        (103568, '2277516510e42b3c4cfee02815e0e202551168d0d2b7f49300b0d613fe99606c'), (
            (102534, '4b6cf170a53ae8eeef6f70540f033b4e0746e030c6b4d59fcdc6dde9a299d3bc'),
            (103568, '2277516510e42b3c4cfee02815e0e202551168d0d2b7f49300b0d613fe99606c'),
        )),
    'plugins/modules/math.numeric/module.ini': (
        (16827, '3a4860ba0b45480193e8aa88a2ac3e9e2f2dd4765503405848e9407f8b0ec8ad'), (
            (16789, 'e344b9bd7477e783a7ff2bfa7209e9728cdaafec560dc8a8fcd193bcb9094e8a'),
            (16809, '8f9d4c8bf812e934682949918c9a33c0c0e62c2e027082c347647c3b571e17e8'),
            (16809, 'b43bf0e233e334f2946eaf21a26ab5e9a4798f2089c3e58aea874e1b0268d505'),
            (16827, '3a4860ba0b45480193e8aa88a2ac3e9e2f2dd4765503405848e9407f8b0ec8ad'),
        )),
}

PACKET_ORIGIN_PINS = {
    'core/mathematics/ast_function_inspection_v1.py': ((12661, '232f9ea3c9335522916afbda3a145bd3a201ab132849169448a1a119e573bf83'), (13310, 'e366c508287b1306db2edc3133b6ce77c5121c87533531226e5433e603f620e4')),
    'core/python/gxtxt_function_execution_v1.py': ((28817, 'b1b0efd3c153bc3a45fc0cc015cf993446f097f1c75598141646cce1f2d87307'), (29094, '609ded85705416d135d6c2a33dd35f6b855451e146d669df3bd4605ff7de395b')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((10240, '6852b09bb1c0228bfdbb47fcd6d82ae16d324927fe253c16d47ce57f51537b4c'), (10559, '1be78287a36f205daa3849a79ab1002a6033a66c2d508f3c347993a1e5f122b8')),
    'core/python/gxtxt_function_object_host_v1.py': ((31865, '582f2d847105a33427082d8bf3e6e224331c21faca6a40b170bd51fd49335dae'), (32245, 'c11e683c0a2113949bd29062804fa514e62024d23e51233e5e02f5032360f1af')),
    'core/python/gxtxt_installed_provider_context_v1.py': ((13767, '5da79fc7498245b67d6fb3eebad0b3bf5ae380946237272d7ba1724690af5f8d'), (13861, 'c72e9de08ff903cde3f1c0d7fdec5d7db6012da43423332bc1e7e9e0b1a875c6')),
    'core/python/gxtxt_koren_static_host_v1.py': (None, (12797, '1f688091164ced915af7b1c543e19c6181991368f5b2c77a7526276c49a030d1')),
    'core/python/gxtxt_mathematical_worker_v1.py': ((28738, '7994da2c24c6c783806a9a517cc83785613896c14e31451e2f1cd0d48d76fcdf'), (28979, '08433570a04996150eb8c582cefe436a5af59efbf9b41779183d72644e7824e6')),
    'core/script_bindings/mathematical_model_provider.py': ((27403, 'ddb245e6ae98700c39c58e5175d572e046df8b3530220bb18c8ffac9ae5eedf7'), (28369, '36a8461e2dce8612f8f97d81cff5d3faa84c8afd63c9a0b6e943b83756904af5')),
    'core/tcl/dataset_scientific_read_gui_v1.script_bridge_policy.json': ((149049, 'f5941839bcc0baa491ff40508236ee1add9f72799068f6df6ae4f73c7a11a54f'), (184722, '2c282bd7b8f16651dcc049f9d954f227718707737fbc0d1d833d390e2a89174a')),
    'core/tcl/dataset_scientific_read_gui_v1.tcl': ((36626, '76e8483d01a8bf5c80046e1e8b7c78fab21adc5260689f35a0afd9a58a0c6ee4'), (36822, '3c201ce66a5d7f2a4e74b4ce2a514a9c65afbf7663e2a48cb8a922245fe622e6')),
    'core/tcl/mathematical_canvas_v1.tcl': ((32963, 'bbfb77b68cc32976c6ec884e1d9628048b4900c14c370e85d07d99eab42f2c33'), (33386, '0e6c27adc1bc54b2641c76c05b6ccc80ce52148aacdba578a2d8258e92d449f1')),
    'core/tcl/mathematical_function_gui_v1.tcl': ((36971, '75e46784780244f7ec14d74e5e1c8254a7ab48b6f09ede4127ccf1204441d89e'), (36993, '6685d8f77d89c7ecb235f46cd2c503cd173b8ff0c8286cd68a89d566fa74578e')),
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': ((128296, '55520fb824a33aacef0ab18510e62d296143c6e8f049cdda354002422548a5ad'), (131302, '8bf0f6f07c41dd8c8111fa6fdfdd5a6beafea91b635a9bcc7805998858cef952')),
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': ((349087, '1110ce7d3fc8e9d04484176f6d7288dc980cbbfb118a3b047b78bbc8bc7f321b'), (390270, '88f8ce4152bab374a09ff06d73ace6491353a71b324101169f475f2bcc0fc503')),
    'core/tcl/mathematical_worker_v1.tcl': ((41129, 'e59d31340d023ca5cb88b1fdc667529015351c1396e30cdd3290967c0c103033'), (41306, '018d33d22b9fdc7af9dd2c6cb719fe49aaa6f2c53c6739c0cef0f3d8410d29df')),
    'core/tcl/native2d_preview_v1.tcl': ((17380, '96305efa0116a84015db01dd04ce9acae7e941270fa3489673ca674743f33383'), (18532, '937abfaba3e1588eaf35423fe5da7b1052d513558ae34dec9eb3cd81426b9013')),
    'core/tcl/script_library_host_v1.tcl': ((106378, '52a19454499c15cdea594c785877fe7bc11e040e610f5dd63975b612a2955c9d'), (106661, '3a1465397735bcfc31cd5780fb5a21bbc973b8a8ff15815b676a8b50843deb03')),
    'core/tcl/viewer_development_api_v1.script_bridge_policy.json': ((201026, '341609a0807819d08223e32de075fa3339c6e8c36b744dd46c44b1b72abb7d35'), (258717, '7c364089cc69bfe504349b6aa0099dddb88be100b9cf21a4c3030b5b894ab344')),
    'core/tcl/viewer_development_api_v1.tcl': ((85382, 'abc2f0c8f3ac72e465a961860d0922df8b1cc42062a17461b46f61914c8756e5'), (85962, '6c8a7a51874d1c33cf41e9670945bd1cb597a02ff7ca1788a4f340fc3bfe97b8')),
    'core/tcl/workspace_scientific_codecs_v1.tcl': ((40722, 'b6e8113eb1b3f1c04e2c56600ced5b0cec26c034e2d3af2f02414610f97eaad8'), (40732, 'c0ca42167538809fe117bdfec6471df534163b6ac89cbdc756ba62cdeb120daf')),
    'plugins/modules/math.numeric/NUMERIC_API_v1.md': ((195794, '13aee319dcc90dbbe962a2521348626d9632fdd7261c71b0230d52274b5dc475'), (196479, 'd2a7a579461f3027704e9d6e6bb99b7c0ef49f835bc4be24ebdd5f4fb1de2583')),
    'plugins/modules/math.numeric/SHA256SUMS': ((14312, '727e8a4e6bd8a8acbb6fdd6373a06ad65f62191a1c20b93343ea1495a7009e95'), (14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182')),
    'plugins/modules/math.numeric/SHA256SUMS.txt': ((14312, '727e8a4e6bd8a8acbb6fdd6373a06ad65f62191a1c20b93343ea1495a7009e95'), (14312, '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': ((21208, '194676614dbb5494670100467298123fdb34c3dfb004907db3572f51cc165421'), (22924, '1f299a68107d1f904d84a4d87eeb02e621e78928167995d95ca2e1c077b5a756')),
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': ((44608, '2cf938aa3867edfc78b454ff479ec2d4d073f1372ea530372b746aec7f4fd4db'), (47468, '2df5a7a8b005b177d8cf7fc819a3ff959058d42d268362977e0d2c2cd2ac0d68')),
    'plugins/modules/math.numeric/api/script_bridge_binding.py': ((102534, '4b6cf170a53ae8eeef6f70540f033b4e0746e030c6b4d59fcdc6dde9a299d3bc'), (103568, '2277516510e42b3c4cfee02815e0e202551168d0d2b7f49300b0d613fe99606c')),
    'plugins/modules/math.numeric/module.ini': ((16809, 'b43bf0e233e334f2946eaf21a26ab5e9a4798f2089c3e58aea874e1b0268d505'), (16827, '3a4860ba0b45480193e8aa88a2ac3e9e2f2dd4765503405848e9407f8b0ec8ad')),
}

MARKDOWN_EDITOR_TRANSITIONS = {
    'core/tcl/document_edit_v1.tcl': (
        (46057, '589dbf07e86127e55a4d4c91daaf789271b7b071b056a2642087afdb52ba1ef9'),
        (46584, 'a1dcab0bc13122e0f30d171ba99a805fb8b5654c15b06e7f288ed10e9f4dc15d')),
    'core/tcl/document_editor_ui_v1.tcl': (
        (23982, '74ff202ef83fe32dda9d023d554ed591fc382d8e56f159d43ebf9e7898cc4b5c'),
        (24447, '0540d10a68f61cbe6ba667f52a6131d2f08d5728b8dfaf1d0928400472116565')),
    'core/tcl/document_edit_v1.script_bridge_policy.json': (
        (3236, 'a5e5a7ba38a7bc0184e2d107705ea102999aff61dc705b30ab07ef6d49838487'),
        (3236, '5c0f9f93614ef466982336ad3bc649ca0bffefdb066b1e790443a821e173c2a7')),
}

MARKDOWN_WORKSPACE_TRANSITIONS = {
    'core/tcl/viewer_gui_design_v1.tcl': (
        (205068, 'f101b7262ea6d7297a8d023236b6cc54bd8be4a1c02e77c1bef5857004a9c325'),
        (207251, '523037b4e9818a2202a0d9b56ba1de51111d3b920420f9db5aeb1e9855f65688')),
    'core/tcl/viewer_gui_design_v1.script_bridge_policy.json': (
        (221522, '98ad541eaca7254cbf69d24b1e2f833e0eea837543d861cb8e64450788cd6a35'),
        (221519, '4e81bbf21fdb2b351bea50d5cbc270f99f5f4cf9eb2c23676ba04e0fa58713cd')),
}

INDEXED_REGISTRY_TRANSITIONS = {
    'core/python/dataset_authority.py': (
        (13146, 'f24ddcb92f9334e7d8c4203c1434a291e0b91eb0929f26b27d213f8b3968958c'),
        (16331, 'd5d542a0171607032f6ae41e5db88bb12f1e2affff3ff894705063e969f890c0')),
    'core/tcl/canonical_dataset_api_v2.tcl': (
        (71565, '0a19c16c974242fec02efeb610941b4c17a096a00bead5da8833019be1f2e344'),
        (71599, '7fbc1b134d0dc7759a29714e9354939fbc4fd0b394613c49964b29bbab8f76bb')),
    'core/tcl/dataset_authority_v1.tcl': (
        (21462, '60c008298579c22ad16df31bc6be000936a313f11cf792c14fc3f8c1e099062b'),
        (30885, '01254990b59264178c89514cb997d837c0ce2b886470d7e0b3a49b2f95bdaba6')),
    'core/tcl/dataset_binary_object_v1.script_bridge_policy.json': (
        (19032, 'b0fa17a892a4bc1cb0dbb77b85560240c8ad7a2c4df1a3c9d90d2c42145138a3'),
        (20894, '4325b3690eca596bf494258c70b057524764ad24d9842269718f6450773d03e4')),
    'core/tcl/dataset_catalog_events_v1.tcl': (
        (41022, 'c656a69c39e49e177c52d8132bee58aee58a745a3b5d2aa513d9100637691dbe'),
        (42163, 'd16fee28adf7282f1040f9652361ecf94960105aa0a1422e357ed067a0abeced')),
    'core/tcl/dataset_catalog_worker_v1.tcl': (
        (28656, '7487bbb584831c54c8529aebff311f326a05a8ca9ba0aeae386a1b628bb97477'),
        (29827, '9ec6e43412c0c01bcf90e2a74c9d7c4d864881ff0499bb47f829dc7c76f87d00')),
    'core/tcl/dataset_plot_source_watch_v1.tcl': (
        (24265, '5572d173db6cb1d839f26524d495c582a344d2ffdae7df5a694953623f55acbc'),
        (24479, '2198b9fefd6b9324d5479eac7529fd733ab56f35d519a1666e0db3576cf97a03')),
    'core/tcl/dataset_scientific_read_cleanup_v1.script_bridge_policy.json': (
        (27965, '04a20a2a59bae60c96fcad8478175d45846c86c908d0c276e750e61a35106648'),
        (28996, '5df4786ea39378633e8137a9bb9e3c34af57a23769ab4d07a69eb2cacb0a96f2')),
    'core/tcl/dataset_scientific_read_gui_v1.script_bridge_policy.json': (
        (114880, 'e1800356af122c13efaec300dd2984f362a4cf3fd982acdc388e78c3d48aa9b3'),
        (149049, 'f5941839bcc0baa491ff40508236ee1add9f72799068f6df6ae4f73c7a11a54f')),
    'core/tcl/dataset_scientific_read_gui_v1.tcl': (
        (36428, '809ee4c63e68a04e7838f041ae3e46406f1f4fc3347b343a12591261d1424355'),
        (36626, '76e8483d01a8bf5c80046e1e8b7c78fab21adc5260689f35a0afd9a58a0c6ee4')),
    'core/tcl/dataset_scientific_read_state_v1.tcl': (
        (5967, '6cd154ff10c5f5d3143f40309ad3828e8dea8ada400df279f47a65a5b3209a55'),
        (6248, '06ed0602dc4d61b1b48629d213299929d52b3b5a0cc728d3d110e2fa5e25c499')),
    'core/tcl/dataset_scientific_read_worker.tcl': (
        (9231, '858965cd6934837ad7d23f8cc67b215106e0d638a5eb60eb30a818d18232cc71'),
        (9078, '3d98669dea239c700afb57a9c57e2128612358398fe0c668643983985f2c8f9e')),
    'core/tcl/dataset_variable_schema_api_v2.tcl': (
        (59884, '8ba6fcf498dbe95554930b9d31cb442d734e0a372008c21fc0d8c514e8cd1cdf'),
        (61266, '2c3559dbb9c273f7e8da193d2a94c6be739cfbb8c721d56c4d10a9ede0ea5bf8')),
    'core/tcl/module_api_v1.script_bridge_policy.json': (
        (4602, '39349b257d88e10684cb451bc9d5ac167b29e3d68a6337d2bbd4efdfbc9e4131'),
        (4602, '978b1a803dc399a4fd686759a82e6c53c5d609a8bf97575f18c868f1e96ab65f')),
    'core/tcl/module_api_v1.tcl': (
        (345819, 'f74f5c911414636e31aa7b6df7664a2d43af1883a91e144f6ba2cc09376dbdca'),
        (346059, 'e3e2433904af08c1936e8a1f5110174421d9cb788fb15104969fa6bd2f9d2796')),
    'core/tcl/session_inspection_api_v1.tcl': (
        (29995, 'cdea2a4589473defd78988e738523cf1e0afeba78365b0e8ca8d02cb2c5e58d8'),
        (33084, 'd81f80fe2789896e7b550a29d8655a956aadd8c1dd37522d97f854833f4384c0')),
}

OCTAVE_DEBUGGER_TRANSITIONS = {
    'core/octave/util/gxtxt_debug_capture.m': (
        (4423, '521cf79c206ad83dfa6b00e4283032311978a86f6b4b3d745db5126256054836'),
        (5464, '4256493728c20386560acbe2635aa716fc8d2131ec7afb9795d7f07c39bb1a3f')),
}

# These two compatibility owners depend on each other and are sealed by the
# current installed manifests. All other changed entries have fixed postimages.
_C116_RESEALED = {
    'core/python/gxtxt_function_read_contract_v1.py',
    'core/python/gxtxt_finite_function_evaluation_v1.py',
}
_C116_HOST_TRANSITION = {
    *_C116_RESEALED,
    'core/python/gxtxt_mathematical_worker_v1.py',
    'core/tcl/mathematical_worker_v1.tcl',
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json',
    PLOT_NATIVE3D_POLICY,
    'core/python/gxtxt_function_execution_v1.py',
    'core/python/gxtxt_function_layout_worker_v1.py',
    'core/python/gxtxt_function_layout_worker_v1.script_bridge_policy.json',
    'core/python/gxtxt_function_object_host_v1.py',
    'core/python/gxtxt_installed_provider_context_v1.py',
    'core/python/gxtxt_physical_surface_host_v1.py',
    'core/python/gxtxt_retained_model_execution_v1.py',
    'core/python/gxtxt_script_bridge_server.py',
    'core/script_bindings/mathematical_model_provider.py',
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json',
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json',
    'plugins/modules/math.numeric/SHA256SUMS',
    'plugins/modules/math.numeric/SHA256SUMS.txt',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json',
    'plugins/modules/viewer.native_3d/SHA256SUMS',
    'plugins/modules/viewer.native_3d/SHA256SUMS.txt',
    'plugins/modules/viewer.native_3d/api/native_3d_viewer_api_v1.script_bridge_policy.json',
    'core/mathematics/ast_function_inspection_v1.py',
    'core/mathematics/ast_function_inspection_v1.script_bridge_policy.json',
    'core/tcl/dataset_scientific_read_gui_v1.script_bridge_policy.json',
    'core/tcl/dataset_scientific_read_gui_v1.tcl',
    'core/tcl/mathematical_canvas_v1.script_bridge_policy.json',
    'core/tcl/mathematical_canvas_v1.tcl',
    'core/tcl/mathematical_function_gui_v1.script_bridge_policy.json',
    'core/tcl/mathematical_function_gui_v1.tcl',
    'core/tcl/native2d_preview_v1.tcl',
    'core/tcl/script_library_host_v1.script_bridge_policy.json',
    'core/tcl/script_library_host_v1.tcl',
    'core/tcl/viewer_development_api_v1.script_bridge_policy.json',
    'core/tcl/viewer_development_api_v1.tcl',
    'core/tcl/workspace_scientific_codecs_v1.tcl',
    'plugins/modules/math.numeric/NUMERIC_API_v1.md',
    'plugins/modules/math.numeric/api/script_bridge_binding.py',
    'plugins/modules/math.numeric/module.ini',
}

# Reviewed current routing postimages in the historical Numeric closures.
PIECEWISE_HOST_PINS = {
    'plugins/modules/math.numeric/module.ini': '3a4860ba0b45480193e8aa88a2ac3e9e2f2dd4765503405848e9407f8b0ec8ad',
    'plugins/modules/math.numeric/api/script_bridge_binding.py': '2277516510e42b3c4cfee02815e0e202551168d0d2b7f49300b0d613fe99606c',
    'plugins/modules/math.numeric/NUMERIC_API_v1.md': 'd2a7a579461f3027704e9d6e6bb99b7c0ef49f835bc4be24ebdd5f4fb1de2583',
    'core/tcl/workspace_scientific_codecs_v1.tcl': 'c0ca42167538809fe117bdfec6471df534163b6ac89cbdc756ba62cdeb120daf',
    'core/tcl/viewer_development_api_v1.tcl': '6c8a7a51874d1c33cf41e9670945bd1cb597a02ff7ca1788a4f340fc3bfe97b8',
    'core/tcl/viewer_development_api_v1.script_bridge_policy.json': '7c364089cc69bfe504349b6aa0099dddb88be100b9cf21a4c3030b5b894ab344',
    'core/tcl/script_library_host_v1.tcl': '3a1465397735bcfc31cd5780fb5a21bbc973b8a8ff15815b676a8b50843deb03',
    'core/tcl/script_library_host_v1.script_bridge_policy.json': 'faecc79a9f39a580bffd359989591060689da3becaf5849f1072a188f24ddfa4',
    'core/tcl/native2d_preview_v1.tcl': '937abfaba3e1588eaf35423fe5da7b1052d513558ae34dec9eb3cd81426b9013',
    'core/tcl/mathematical_function_gui_v1.tcl': '6685d8f77d89c7ecb235f46cd2c503cd173b8ff0c8286cd68a89d566fa74578e',
    'core/tcl/mathematical_function_gui_v1.script_bridge_policy.json': '6a5b6851d03da42b7c4ba375c83b03deed001cbcf65fef0e71e74267a88b8fa8',
    'core/tcl/mathematical_canvas_v1.tcl': '0e6c27adc1bc54b2641c76c05b6ccc80ce52148aacdba578a2d8258e92d449f1',
    'core/tcl/mathematical_canvas_v1.script_bridge_policy.json': 'ee4e5cd0d9e937bf811e14d6df2ed9deda2a5278ff5c72071ec9ce390f28b631',
    'core/tcl/dataset_scientific_read_gui_v1.tcl': '3c201ce66a5d7f2a4e74b4ce2a514a9c65afbf7663e2a48cb8a922245fe622e6',
    'core/tcl/dataset_scientific_read_gui_v1.script_bridge_policy.json': '2c282bd7b8f16651dcc049f9d954f227718707737fbc0d1d833d390e2a89174a',
    'core/mathematics/ast_function_inspection_v1.script_bridge_policy.json': '11eba77324e0522b674c14c2cf3941cdce2d3146d8fd3affce5fc5e5ab12f4b4',
    'core/mathematics/ast_function_inspection_v1.py': 'e366c508287b1306db2edc3133b6ce77c5121c87533531226e5433e603f620e4',
    **{path: installed[1] for path, (_, installed) in MARKDOWN_EDITOR_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in SESSION_PERFORMANCE_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in RESOURCE_CLI_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in REGISTERED_JOB_SNAPSHOT_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in SCOPED_PUBLICATION_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in TARGETED_DATASET_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in PRODUCER_REGISTRY_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in PRIVATE_REGISTRY_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in INDEXED_REGISTRY_TRANSITIONS.items()},
    **{path: installed[1] for path, (_, installed) in OCTAVE_DEBUGGER_TRANSITIONS.items()},
    PLOT_NATIVE3D_POLICY: CURRENT_PLOT_NATIVE3D_POLICY[1],
    'core/python/gxtxt_core_mathematical_algebra_service.py': '8cdaa5b8a7dc1e86ebcbf63ed620ccb7f9774183891140b4abac14ff46f5f153',
    'core/python/gxtxt_function_execution_v1.py': '609ded85705416d135d6c2a33dd35f6b855451e146d669df3bd4605ff7de395b',
    'core/python/gxtxt_function_object_host_v1.py': 'c11e683c0a2113949bd29062804fa514e62024d23e51233e5e02f5032360f1af',
    'core/python/gxtxt_mathematical_worker_v1.py': '08433570a04996150eb8c582cefe436a5af59efbf9b41779183d72644e7824e6',
    'core/python/gxtxt_script_bridge_server.py': 'b036b0e06ece06fb7b8d806536c2192230a89d8955131f965244cd255f3b96b1',
    'core/tcl/finite_polynomial_numeric_guard_v1.tcl': '483e69390bc0c01bc1347f498367d05b62eb147662d4ffeb2728cb004aca78df',
    'core/tcl/mathematical_worker_v1.script_bridge_policy.json': 'd7afecb968902f96a84a273008ff1c8e5274d0f750e9d1ccf94f6e7284634732',
    'core/tcl/mathematical_worker_v1.tcl': '5d80337a708df445add973208a4a3dfbb10dee61625401536c0742b24eaa8952',
    'core/tcl/portable_resource_api_v1.script_bridge_policy.json': '78fedf9a341902017aa35922213d02301b568d7bfdcf586dcdb351624d51af6f',
    'plugins/modules/math.numeric/SHA256SUMS': '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182',
    'plugins/modules/math.numeric/SHA256SUMS.txt': '89ba353142beefe88e9320f90003cb266b48e643eca1bb6dd031a562d7840182',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_faithful_v1.script_bridge_policy.json': '1f299a68107d1f904d84a4d87eeb02e621e78928167995d95ca2e1c077b5a756',
    'plugins/modules/math.numeric/api/c/gxtxt_numeric_reductions_v1.script_bridge_policy.json': '2df5a7a8b005b177d8cf7fc819a3ff959058d42d268362977e0d2c2cd2ac0d68',
    'core/python/gxtxt_physical_surface_host_v1.py': 'ab66fc9bbf8bbc4eb452ccb6b34d2ff0d46b1c4f46139705dc8db55a9472642d',
    'core/python/gxtxt_function_layout_worker_v1.py': '1be78287a36f205daa3849a79ab1002a6033a66c2d508f3c347993a1e5f122b8',
    'core/python/gxtxt_function_layout_worker_v1.script_bridge_policy.json': '3a0b2e3aee31475a359176a75b463a38aee37dd01cefb544725bdd9aeca1de2f',
    'core/python/gxtxt_installed_provider_context_v1.py': 'c72e9de08ff903cde3f1c0d7fdec5d7db6012da43423332bc1e7e9e0b1a875c6',
    'core/python/gxtxt_retained_model_execution_v1.py': 'ba17fdebf3f5d7d3d3106d21f1366be7a9c1a24cf8dd785bb58e4b07dafba651',
    'core/script_bindings/mathematical_model_provider.py': '36a8461e2dce8612f8f97d81cff5d3faa84c8afd63c9a0b6e943b83756904af5',
    'core/tcl/mathematical_function_object_v1.script_bridge_policy.json': '8bf0f6f07c41dd8c8111fa6fdfdd5a6beafea91b635a9bcc7805998858cef952',
    'plugins/modules/viewer.native_3d/SHA256SUMS': 'b30b775250ba9b2111eb4349a28bfa9f5a91c4e979d3bd449fbb6878e9666b39',
    'plugins/modules/viewer.native_3d/SHA256SUMS.txt': 'b30b775250ba9b2111eb4349a28bfa9f5a91c4e979d3bd449fbb6878e9666b39',
    'plugins/modules/viewer.native_3d/api/native_3d_viewer_api_v1.script_bridge_policy.json': '528a94cebdf2e0f8cfc6ee5ed66507cb919bbdf19be8e8f22f759f474c527285',
}


class ReadContractError(ValueError):
    def __init__(self, code, message):
        self.code = code
        super().__init__(message)


def fail(message):
    raise ReadContractError('ReadContractUnavailable', message)


def _check_catalog(historical, current, read_framework):
    for key in ('schema', 'provider_schema'):
        if historical.get(key) != current.get(key):
            fail('Historical scientific schema and operator registrations are incompatible')
    old_rows, new_rows = historical.get('schemas'), current.get('schemas')
    old_ops, new_ops = historical.get('operators'), current.get('operators')
    if not all(type(rows) is list for rows in (old_rows, new_rows, old_ops, new_ops)):
        fail('Historical scientific schema registrations are unavailable')
    if new_rows[:len(old_rows)] != old_rows or new_ops[:len(old_ops)] != old_ops:
        fail('Historical scientific schema and operator registrations are incompatible')

    nested_schemas = [{'schema_id': 'urn:gxtxt:p012:proposal:operator:source-function_composition:v1', 'path': 'core/mathematics/runtime/source_function_composition_v1.schema.json', 'sha256': 'c55aab1bddb7c35a4a6053edbaee4b631ad7d9a9aa9f6f73641dad96273d749f'}, {'schema_id': 'urn:gxtxt:mathematics:nested-polynomial-evaluation-wire:v1', 'path': 'core/mathematics/runtime/nested_polynomial_evaluation_wire_v1.schema.json', 'sha256': '9fc3aa1387b96ea19644bbdf798b3992a27e7d31c3870f5c2567eb0e09609239'}]
    nested_ids = {row['schema_id'] for row in nested_schemas}
    nested_present = [row for row in new_rows if row['schema_id'] in nested_ids]
    nested_active = any(row.get('provider_id') == 'function.quantity_nested_polynomial_v1'
                        for row in current.get('function_profiles', []))
    if nested_present != (nested_schemas if nested_active else []):
        fail('The nested provider requires both exact reviewed current schema rows')
    additions = new_rows[len(old_rows):]
    operators = new_ops[len(old_ops):]
    ids = [row['schema_id'] for row in additions]
    transitions = [[], list(FINITE_SCHEMA_ADDITIONS), [DENSE_SCHEMA],
                   [*FINITE_SCHEMA_ADDITIONS, DENSE_SCHEMA]]
    schema_end = len(new_rows)
    # Recognize only the exact appended request schemas in release order.
    request_extensions = (
        ('urn:gxtxt:mathematics:bounded-piecewise-extrema:v1', 'core/mathematics/runtime/bounded_piecewise_extrema_v1.schema.json', '2eeb57bf312770f12ec4edfa3738f0a6734d7045451f8adea478629cacc2fb6b'),
        ('urn:gxtxt:mathematics:piecewise-study-window:v1', 'core/mathematics/runtime/piecewise_study_window_v1.schema.json', 'b5b02398e8d6e54c9f1e667f49233f6e86e88532b0c0e826faebd690dd8e9790'),
        ('urn:gxtxt:mathematics:nested-polynomial-evaluation-wire:v1', 'core/mathematics/runtime/nested_polynomial_evaluation_wire_v1.schema.json', '9fc3aa1387b96ea19644bbdf798b3992a27e7d31c3870f5c2567eb0e09609239'),
        ('urn:gxtxt:p012:proposal:operator:source-function_composition:v1', 'core/mathematics/runtime/source_function_composition_v1.schema.json', 'c55aab1bddb7c35a4a6053edbaee4b631ad7d9a9aa9f6f73641dad96273d749f'),
        ('urn:gxtxt:mathematics:finite-term-selection-wire:v1', 'core/mathematics/runtime/finite_term_selection_wire_v1.schema.json', 'a8ae1c35988f46a1a063147e7f9b6a8883b176a60d169329c1f6da2731764b99'),
        ('urn:gxtxt:mathematics:formal-chart-family-operator:v1', 'core/mathematics/runtime/formal_chart_operator_v1.schema.json', '955164d4033bc3825c47c9f276b6d6873af622f1f57185f10097349aa3e5d0ff'),
        ('urn:gxtxt:mathematics:formal-chart-recipe:v1', 'core/mathematics/runtime/formal_chart_recipe_v1.schema.json', 'c8a4aba4d8d6fa30bc52d91ae27b44fe4e438baf5f03d101e750486a9d7907d6'),
        ('urn:gxtxt:mathematics:piecewise-ordinary-first-derivative-wire:v1', 'core/mathematics/runtime/piecewise_ordinary_derivative_wire_v1.schema.json', 'da90620d0936f8afb80f94dea8b8a19565b137319f1953a242218b8110118477'),
        ('urn:gxtxt:mathematics:piecewise-evaluation-wire:v2', 'core/mathematics/runtime/piecewise_evaluation_wire_v2.schema.json', 'c842b0ab16016ade1c7e2e070f3d562238791816a0f3557510ca7ee71d3af002'),
        ('urn:gxtxt:mathematics:pointwise-evaluation-wire:v1', 'core/mathematics/runtime/pointwise_evaluation_wire_v1.schema.json', '1ba9668b4179e0f3984eb7ce2b6ad9160036e040ba032f24be552b990fa1e3ac'),
        ('urn:gxtxt:mathematics:quantity-expression-evaluation-wire:v1', 'core/mathematics/runtime/quantity_expression_evaluation_wire_v1.schema.json', '1bffa7d5cd22076dc12e858c4358a3a62887d94061f4f373922eebc2d75bc866'),
        ('urn:gxtxt:mathematics:accepted-polynomial-request:v1', 'core/mathematics/runtime/accepted_polynomial_request_v1.schema.json', '78d85bb5f90ce0a131d3756801f5088f78080ff0cfc59b85d29b56507e32c1cc'),
        ('urn:gxtxt:mathematics:variational-quadratic-request:v1', 'core/mathematics/runtime/variational_quadratic_request_v1.schema.json', '7018f9bc9fa9421e381e6eddbcb3fdb7ab0e0a7159d0e196a513e2c772d3fc30'),
        ('urn:gxtxt:mathematics:laplace-pulse-function:v1', 'core/mathematics/runtime/laplace_pulse_function_v1.schema.json', '987c26549dc817dd885f736d5609277caa9a3fea42d6222c2a4dc1516449a987'),
        ('urn:gxtxt:mathematics:laplace-pulse-domains:v1', 'core/mathematics/runtime/laplace_pulse_domains_v1.schema.json', '532dd5feac8789e9f094efa4a9641bbe0c4ca28b40ed951799eafdff347b3808'),
        ('urn:gxtxt:mathematics:laplace-pulse-request:v1', 'core/mathematics/runtime/laplace_pulse_request_v1.schema.json', 'c59bd3c7940187ef19ca3f41468c091bd07d289a1dde470d5940764af50a3fc5'),
        (FOURIER_REQUEST, FOURIER_REQUEST_PATH, FOURIER_REQUEST_SHA256),
        (KOREN_REQUEST, KOREN_REQUEST_PATH, KOREN_REQUEST_SHA256),
        (PHYSICAL_REQUEST, PHYSICAL_REQUEST_PATH, PHYSICAL_REQUEST_SHA256),
    )
    for schema_id, path, digest in request_extensions:
        if ids and ids[-1] == schema_id:
            if new_rows[schema_end-1] != dict(schema_id=schema_id, path=path, sha256=digest):
                fail('An installed Function request differs from its exact registered schema: ' + schema_id)
            ids = ids[:-1]
            schema_end -= 1
    if ids and ids[-1] == PIECEWISE_SCHEMA:
        predecessor = dict(schema_id=PREFIX_SCHEMA, path=PREFIX_SCHEMA_PATH, sha256=PREFIX_SCHEMA_SHA256)
        if (schema_end < 2 or new_rows[schema_end - 2] != predecessor
                or new_rows[schema_end - 1].get('sha256') != PIECEWISE_SCHEMA_SHA256):
            fail('The installed piecewise wire must follow the exact prefix schema')
        ids = ids[:-1]
        schema_end -= 1
    if ids and ids[-1] == PREFIX_SCHEMA:
        prefix_row = new_rows[schema_end - 1]
        dense_index = schema_end - 2
        if (dense_index < 0 or new_rows[dense_index].get('schema_id') != DENSE_SCHEMA
                or prefix_row.get('sha256') != PREFIX_SCHEMA_SHA256):
            fail('The installed prefix wire schema must follow the exact indexed extension')
        ids = ids[:-1]
    if ids not in transitions:
        fail('Historical scientific schema registrations differ from the fixed finite extensions')
    approved = {**FINITE_SCHEMA_ADDITIONS, DENSE_SCHEMA: DENSE_SCHEMA_PATH,
                PREFIX_SCHEMA: PREFIX_SCHEMA_PATH, PIECEWISE_SCHEMA: PIECEWISE_SCHEMA_PATH,
                **{key:path for key,path,_ in request_extensions}}
    nested_operator = {'operator_id': 'gxtxt.math.source.function_composition.v1', 'schema_id': 'urn:gxtxt:p012:proposal:operator:source-function_composition:v1', 'schema_sha256': 'c55aab1bddb7c35a4a6053edbaee4b631ad7d9a9aa9f6f73641dad96273d749f'}
    nested_added = any(row['schema_id'] == nested_operator['schema_id'] for row in additions)
    if nested_added:
        if (not operators or operators[-1] != nested_operator
                or any(row['operator_id'] == nested_operator['operator_id'] for row in old_ops)):
            fail('The installed nested Function operator differs from its exact registered schema')
        operators = operators[:-1]
    formal_operator = dict(operator_id='gxtxt.math.formal.chart_family.v1',
                           schema_id='urn:gxtxt:mathematics:formal-chart-family-operator:v1', schema_sha256='955164d4033bc3825c47c9f276b6d6873af622f1f57185f10097349aa3e5d0ff')
    formal_added = any(row['schema_id'] == 'urn:gxtxt:mathematics:formal-chart-family-operator:v1' for row in additions)
    if formal_added:
        if (not operators or operators[-1] != formal_operator
                or any(row['operator_id'] == formal_operator['operator_id'] for row in old_ops)):
            fail('The installed formal chart operator differs from its exact registration')
        operators = operators[:-1]
    dense = DENSE_SCHEMA in ids
    if dense:
        dense_row = additions[ids.index(DENSE_SCHEMA)]
        expected = dict(operator_id=DENSE_OPERATOR, schema_id=DENSE_SCHEMA,
                        schema_sha256=dense_row['sha256'])
        if (dense_row['sha256'] != DENSE_SCHEMA_SHA256 or operators != [expected]
                or any(row['operator_id'] == DENSE_OPERATOR for row in old_ops)):
            fail('The installed dense operator extension differs from its exact registration')
    elif operators:
        fail('Historical scientific operator registrations differ from the fixed finite extensions')

    old_ids = {row['schema_id'] for row in old_rows}
    old_paths = {row['path'] for row in old_rows}
    for row in additions:
        if (type(row) is not dict or set(row) != {'schema_id', 'path', 'sha256'}
                or row['schema_id'] in old_ids or row['path'] in old_paths
                or approved.get(row['schema_id']) != row['path']
                or type(row['sha256']) is not str or re.fullmatch('[a-f0-9]{64}', row['sha256']) is None):
            fail('The installed finite schema extension differs from its exact registrations')
        raw = read_framework(row['path'], 1048576, row['sha256'])
        if (type(raw) is not bytes or hashlib.sha256(raw).hexdigest() != row['sha256']
                or json.loads(raw).get('$id') != row['schema_id']):
            fail('The installed finite schema bytes differ from their catalog registration')


def series_actor_reference(catalog, manifest_sha, current_sha):
    previous = SERIES_ACTORS.get(manifest_sha)
    if previous is None:
        return None
    path = f'plugins/models/{SERIES_PROVIDER}/read_contracts/{manifest_sha}/numeric-prefix-backend.json'
    archive = dict(path=path,sha256=previous)
    profile = dict(provider_id=SERIES_PROVIDER, backend_manifest=dict(path=SERIES_BACKEND,sha256=current_sha))
    row = dict(provider_id=SERIES_PROVIDER,source_manifest_sha256=manifest_sha,archived_actor=archive,
               current_actor_sha256=current_sha,compatibility='same-geometric-prefix-program.v1')
    matches = [value for value in catalog.get('series_execution_compatibility', [])
               if value.get('source_manifest_sha256') == manifest_sha]
    if matches == [row] and catalog.get('series_execution_profiles') == [profile]:
        return archive
    return None


def qualified_finite_actor(context, source):
    """Select a declared legacy route without opening optional Numeric files."""
    saved = [row['content_sha256'] for row in source['provider']['dependencies']
             if row['id'] == 'NUMERIC_API_v1']
    current = context.finite_backend_sha256
    if saved == [current]:
        return current
    read_contract = getattr(context, 'read_contract', {})
    release_actor = read_contract.get('release_actor')
    if release_actor is not None and saved == [release_actor['archived']['sha256']] and current == release_actor['current']['sha256']:
        return current
    contract = read_contract.get('reference', {})
    if getattr(context, 'provider', None) == SERIES_PROVIDER:
        archive = series_actor_reference(context.catalog_value,contract.get('manifest_sha256'),current)
        return archive['sha256'] if archive and saved == [archive['sha256']] else None
    if saved not in ([C105_FINITE_ACTOR], [C108_FINITE_ACTOR], [C114_FINITE_ACTOR]):
        return None
    if getattr(context, 'provider', None) != FINITE_PROVIDER:
        return None
    legacy = [row['backend_manifest'] for row in context.catalog_value.get('finite_execution_profiles', [])
              if row['provider_id'] == FINITE_PROVIDER]
    if len(legacy) != 1 or legacy[0].get('path') != FINITE_NUMERIC_BACKEND:
        return None
    expected = [dict(provider_id=FINITE_PROVIDER, source_manifest_sha256=C105_FINITE_MANIFEST,
                     archived_actor=dict(path=C105_FINITE_ACTOR_ARCHIVE, sha256=C105_FINITE_ACTOR),
                     current_actor_sha256=legacy[0]['sha256'], compatibility='c105-finite-program-v1')]
    rows = context.catalog_value.get('finite_execution_compatibility', [])
    if type(rows) is not list:
        return None
    if saved != [C105_FINITE_ACTOR] or len(rows) > 1:
        dense = dict(path=FINITE_DENSE_BACKEND, sha256=current)
        profiles = [row['backend_manifest'] for row in context.catalog_value.get('finite_dense_execution_profiles', [])
                    if row['provider_id'] == FINITE_PROVIDER]
        if profiles != [dense]:
            return None
        schemas = context.catalog_value.get('schemas', [])
        piecewise_rows = [row for row in schemas if row.get('schema_id') == PIECEWISE_SCHEMA
                          or row.get('path') == PIECEWISE_SCHEMA_PATH]
        expected_schema = dict(schema_id=PIECEWISE_SCHEMA, path=PIECEWISE_SCHEMA_PATH, sha256=PIECEWISE_SCHEMA_SHA256)
        if piecewise_rows and piecewise_rows != [expected_schema]:
            return None
        piecewise_successor = bool(piecewise_rows)
        for manifest_sha, (actor, path) in DENSE_ACTORS.items():
            if manifest_sha == C114_FINITE_MANIFEST and not piecewise_successor:
                break
            expected.append(dict(provider_id=FINITE_PROVIDER, source_manifest_sha256=manifest_sha,
                                 archived_actor=dict(path=path, sha256=actor), current_actor_sha256=current,
                                 compatibility='c108-indexed-finite-program-v2'))
    if (rows == expected and any(row['source_manifest_sha256'] == contract.get('manifest_sha256')
                                 and [row['archived_actor']['sha256']] == saved for row in expected)):
        return saved[0]
    return None


def c116_actor(context, collection):
    """Capture one exact registered C116 intermediate through the held scientific file owner."""
    routes = {
        'finite_execution_profiles': (FINITE_PROVIDER, FINITE_NUMERIC_BACKEND),
        'finite_dense_execution_profiles': (FINITE_PROVIDER, FINITE_DENSE_BACKEND),
        'series_execution_profiles': (SERIES_PROVIDER, SERIES_BACKEND),
    }
    if collection not in routes or context.provider != routes[collection][0]:
        fail('Unknown C116 numerical actor route')
    provider, path = routes[collection]
    manifest = C116_MANIFESTS[provider]
    predecessor = select(context.catalog_value, provider, manifest, context.declaration.declaration(),
                         context.profile, context.backend, context._framework)
    if predecessor['reference']['catalog_sha256'] != C116_CATALOG:
        fail('The numerical intermediate requires its original C116 catalog')
    original_rows = predecessor['catalog'].get(collection)
    current_rows = context.catalog_value.get(collection)
    if (not isinstance(original_rows, list) or len(original_rows) != 1
            or original_rows[0].get('provider_id') != provider
            or original_rows[0]['backend_manifest'].get('path') != path
            or current_rows != [dict(provider_id=provider, backend_manifest=context.evaluation_actor)]
            or context.evaluation_actor['path'] != path):
        fail('The original and active numerical actor registrations do not match the selected C116 route')
    archive = f"plugins/models/{provider}/read_contracts/{manifest}/{path.rsplit('/', 1)[1]}"
    return json.loads(context._framework(archive, 1048576, original_rows[0]['backend_manifest']['sha256']))


def _finite_actor(catalog, manifest):
    actors = [row for row in catalog.get('finite_execution_profiles', []) if row['provider_id'] == FINITE_PROVIDER]
    if len(actors) != 1 or set(actors[0]) != {'provider_id', 'backend_manifest'}:
        fail('The finite Function requires one installed Numeric actor')
    backend = actors[0]['backend_manifest']
    if (set(backend) != {'path', 'sha256'} or backend['path'] != FINITE_NUMERIC_BACKEND
            or type(backend['sha256']) is not str or re.fullmatch('[a-f0-9]{64}', backend['sha256']) is None):
        fail('The finite Function does not bind the exact installed Numeric actor')
    dependency = dict(reference=dict(kind='provider_model', id='NUMERIC_API_v1',
        revision='installed.backend.v1', content_sha256=backend['sha256']),
        provider_version='1.67.0', required_for=['evaluate'])
    api = dict(dependency_id='dep.numeric', api_id='NUMERIC_API_v1', minimum_api_version=1,
               capabilities=['bounded_indexed_sum'], required_for=['evaluate'])
    if (manifest['pinned_dependencies'][1:] != [dependency] or manifest['required_apis'] != [api]):
        fail('The finite Function does not preserve its registered Numeric dependency')
    operations = [op for op in manifest['operations'] if op['operation_id'] == 'evaluate']
    if len(operations) != 1:
        fail('The finite declaration must bind exactly one numerical operation')
    numeric_sha = operations[0]['authority']['implementation_sha256']
    if type(numeric_sha) is not str or not re.fullmatch('[a-f0-9]{64}',numeric_sha):
        fail('The finite declaration has no original numerical launcher identity')
    return backend, numeric_sha


def _finite_evaluation(constructor, numeric_sha):
    operation = deepcopy(constructor)
    operation.update(operation_id='evaluate', label='Evaluate a published finite polynomial sum',
        description='Evaluate ordered binary64 samples using the canonical Function source, declared finite traversal and original Unit plans.',
        result_kinds=['numeric_result'], result_schema_ref=FINITE_EVALUATION_WIRE, classification_policy='fixed',
        possible_classifications=['numerical'], dependency_ids=['dep.numeric'],
        restriction_reason='Requires the canonical Dataset reader and explicit stored binary64 evaluation permission.')
    operation['arguments'].append(dict(name='queries', schema_ref=FINITE_QUERIES, required=True, nullable=False,
        meaning='Ordered coordinates encoded as exact IEEE binary64 bits in the coordinate Unit.'))
    operation['authority'] = dict(owner_kind='module', owner_id='math.numeric', api_id='NUMERIC_API_v1',
        api_version=1, operation_id='finite_polynomial_evaluate', implementation_sha256=numeric_sha,
        admission='installed_registered_public_owner')
    return operation


def _upgrade_finite_constructor(manifest, profile, current_manifest,
                                old_files, new_files, numeric_sha, read_framework):
    if (manifest['provider_version'] != '1.0.0' or profile.get('semantic_rule_id') != FINITE_RULE_V1
            or len(manifest['operations']) != 1 or manifest['operations'][0]['operation_id'] != 'construct_function'):
        fail('Only the original notation-only finite constructor can use this successor read contract')
    old_rule = old_files.get(FINITE_RULE_SOURCE_V1)
    new_rule = new_files.get(FINITE_RULE_SOURCE_V2)
    domain = old_files.get(FINITE_DOMAIN_SOURCE)
    constructor = manifest['operations'][0]
    if (old_rule is None or new_rule is None or domain is None
            or manifest['implementation_sha256'] != domain['sha256']
            or constructor['restriction_reason'] != (
                'Complete declared source only; numerical evaluation, convergence proofs and scientific inference are not granted.')
            or constructor['semantic_validator_ids'] != [FINITE_RULE_V1]
            or constructor['authority']['implementation_sha256'] != old_rule['sha256']
            or profile['rule_source_sha256'] != manifest['implementation_sha256']):
        fail('The finite transition lacks an exact original and successor constructor source')
    raw = read_framework(FINITE_RULE_SOURCE_V2, new_rule['size'], new_rule['sha256'])
    if (type(raw) is not bytes or len(raw) != new_rule['size']
            or hashlib.sha256(raw).hexdigest() != new_rule['sha256']):
        fail('The installed finite successor constructor changed')
    manifest['provider_version'] = '1.1.0'
    manifest['required_apis'] = current_manifest['required_apis']
    manifest['pinned_dependencies'].append(current_manifest['pinned_dependencies'][1])
    constructor['semantic_validator_ids'] = [FINITE_RULE_V2]
    constructor['authority']['implementation_sha256'] = new_rule['sha256']
    constructor['restriction_reason'] = (
        'Construct and check the declared source. Sampling requires a separate canonical Dataset evaluation.')
    manifest['operations'].append(_finite_evaluation(constructor, numeric_sha))
    profile.update(profile_id='gxtxt.finite-polynomial-sum.source.v2', semantic_rule_id=FINITE_RULE_V2)


def _dense_predecessor(catalog, manifest, profile, backend, read_framework):
    """Prove the indexed extension against C105 before using its archived scientific rules."""
    rows = [r for r in catalog['function_read_contracts'] if r['provider_id'] == FINITE_PROVIDER
            and r['manifest_sha256'] == C105_FINITE_MANIFEST]
    if len(rows) != 1:
        fail('The indexed provider requires its exact C105 predecessor')
    prefix = 'plugins/models/'+FINITE_PROVIDER+'/read_contracts/'+C105_FINITE_MANIFEST+'/'
    original = {}
    for field,key in (('provider','manifest_sha256'),('profile','profile_sha256'),('catalog','catalog_sha256')):
        raw = read_framework(prefix+field+'.json',2097152 if field == 'catalog' else 1048576,rows[0][key])
        if hashlib.sha256(raw).hexdigest() != rows[0][key]:
            fail('The C105 predecessor bytes differ from their archived references')
        original[field] = json.loads(raw)
    expected = deepcopy(original['provider'])
    prior_profile = original['profile']
    if (prior_profile['semantic_rule_id'] != FINITE_RULE_V2 or prior_profile['provider_id'] != FINITE_PROVIDER
            or prior_profile['backend_manifest']['sha256'] != expected['pinned_dependencies'][0]['reference']['content_sha256']):
        fail('The predecessor profile differs from the C105 finite scientific contract')
    files = {r['path']:r for r in backend['framework_files']}
    def pin(name):
        path = 'core/mathematics/'+name+'.py'
        row = files[path]
        raw = read_framework(path,row['size'],row['sha256'])
        if hashlib.sha256(raw).hexdigest() != row['sha256']:
            fail('The current indexed source owner differs from its declared digest')
        return row['sha256']
    dense, = [r['backend_manifest'] for r in catalog['finite_dense_execution_profiles'] if r['provider_id'] == FINITE_PROVIDER]
    if dense['path'] != FINITE_DENSE_BACKEND:
        fail('The indexed profile does not bind its registered actor')
    rule = 'gxtxt.rule.finite-polynomial-sum.v3'
    expected.update(provider_version='1.2.0',symbol_kinds=['scalar','vector'],implementation_sha256=pin('finite_dense_domain_v1'))
    expected['notation'].update(serializer_id='gxtxt.ast-indexed-function.notation.v1',
                                serializer_source_sha256=pin('ast_indexed_notation_v1'))
    expected['operations'][0]['authority']['implementation_sha256'] = pin('finite_sum_source_v3')
    for op in expected['operations']:
        op['semantic_validator_ids'] = [rule]
    expected['pinned_dependencies'][0]['reference']['content_sha256'] = profile['backend_manifest']['sha256']
    expected['pinned_dependencies'][1]['reference']['content_sha256'] = dense['sha256']
    expected_profile = deepcopy(prior_profile)
    expected_profile.update(profile_id='gxtxt.finite-polynomial-sum.source.v3', semantic_rule_id=rule,
                            rule_source_sha256=expected['implementation_sha256'])
    expected_profile['backend_manifest']['sha256'] = profile['backend_manifest']['sha256']
    if expected != manifest or expected_profile != profile:
        fail('The indexed successor changes an unqualified finite scientific contract')
    _check_catalog(original['catalog'],catalog,read_framework)
    return original


SHARED_AST_INSPECTOR = 'core/mathematics/ast_function_inspection_v1.py'
KOREN_INSPECTION_ADDITIONS = {
    'core/mathematics/koren_ast_function_inspection_v1.py': (13310, 'e366c508287b1306db2edc3133b6ce77c5121c87533531226e5433e603f620e4'),
    'core/mathematics/koren_ast_function_inspection_v1.script_bridge_policy.json': (1548, '169f4626b54310129f7acd32c42964c948544dbc90246cd2bc485e84e7d2258b'),
}
KOREN_INSPECTION_TRANSITIONS = {
    'core/mathematics/ast_function_inspection_v1.py': ((13310, 'e366c508287b1306db2edc3133b6ce77c5121c87533531226e5433e603f620e4'), (12661, '232f9ea3c9335522916afbda3a145bd3a201ab132849169448a1a119e573bf83')),
    'core/mathematics/ast_function_inspection_v1.script_bridge_policy.json': ((2687, '11eba77324e0522b674c14c2cf3941cdce2d3146d8fd3affce5fc5e5ab12f4b4'), (1682, '33a6e9e75712018fd5edad3482f731d7e7f65a5e29974cb6aed9fcd0e9799164')),
    'core/python/gxtxt_function_layout_worker_v1.py': ((10559, '1be78287a36f205daa3849a79ab1002a6033a66c2d508f3c347993a1e5f122b8'), (10817, 'bbcdddb34a17be8008f46acda5ec08fca248a5871c792679ca63551ab6c09b22')),
    'core/python/gxtxt_function_layout_worker_v1.script_bridge_policy.json': ((103920, '3a0b2e3aee31475a359176a75b463a38aee37dd01cefb544725bdd9aeca1de2f'), (114392, '5e7625b5fd39c2b6c63e46b3973347ff21faf3de033c58c60295f361219968af')),
}


READ_SELECTOR_SOURCE = 'core/python/gxtxt_function_read_contract_v1.py'
PREFIX_ACTOR_SOURCE = 'core/python/gxtxt_geometric_prefix_evaluation_v1.py'
PREFIX_ACTOR_TRANSITION = (
    (9326, '4969057d43f83e14dad9d98a83608f6a39c3d940fc4b52ad7cef97dbde01d564'),
    (9800, 'c5d3d133d220858823b16d95c56896e6e63de59c506865f9880f50fd952af7e0'),
)
SPLIT_INSPECTOR_SELECTOR = (132992, '4ad767cf373026de14abcdd0f40b223ffd3e802ee04b2ac09b5f1a40650ea1ba')


# Exact reviewed changes from the preceding Host to this Viewer and History build.
VIEWER_HISTORY_TRANSITIONS = {
    'core/native2d/bin/gx2dtcl.so': (
        (1794984, '1d3b6f7370f2f944e414708aff8faf13b519d4d065335c6627b0e0cf6e8636dd'),
        (1794984, '25e74d77f1858512041a75bf1b2e1e0ec9cb821478ba49a55137b40f08834c75')),
    'core/native3d/include/native_3d_engine_api_v1.script_bridge_policy.json': (
        (3694497, 'bf87b9c98b06282fae615e3db5994095d72bdd65c374b817cddfbb9bc1d3cc8d'),
        (3836489, '6e9db6803d3ff6c9fa084db79f5f05abd904ab2b7f3c28c682515be51db2b8eb')),
    'core/native3d/include/native_3d_field_api_v1.script_bridge_policy.json': (
        (49113, '52c0ecafe5d71ce0aba9f51508cc03b84008fdc7e87dc5d7e15b51de025720e9'),
        (50009, '7e629b55fc5efb86e628427f8b6c70aed30309926e86199f87bddf783c373aff')),
    'core/native3d/include/native_3d_scientific_figure_api_v1.script_bridge_policy.json': (
        (73622, '1ee0e0400fc49abfa23e4260584a20304b6f9986dbe7536c224c27b840975096'),
        (77618, 'f560243855eaa9a465d6d1aebe914cb6b868e48a7e7f22040fab18951631af88')),
    'core/native3d/lib/libgx3de.so': (
        (1991400, 'df7b512b51b6c7d99d972b2bbb0206bc3820e171c037b9459df08cec8b722f7c'),
        (1991400, 'e344633ea23e3e5e102eb94e46002bd43027c732305e0203b88681db5c89b757')),
    'core/native3d/src/native_3d_engine_api_v1.cpp': (
        (290706, '006290e4a62d7946a30f865c191ef02d3f1b60bc42dff84e6485256d7294aea6'),
        (290775, '06c4a23522b15b10894a917b613933ad701e768b04965428628ecbc54dab890e')),
    'core/tcl/plot_presentation_profile_v1.tcl': (
        (25729, '74ebda653f2dbc93c2087643ce81bd15aaf773ea4026dfbf3e47728121ccf163'),
        (25989, '25018aea25ce765ce65ec6df0a449a3170c97caf4a6cea07a2610d7657ecb8a8')),
    'core/tcl/scientific_history_portable.tcl': (
        (11662, '936a235f214be5b1c20f4e19d3977b249e3c963e7ef1af5626e17489cbafaa99'),
        (13070, '7a4aa78d039b78834e54396594d7863f3d0be7516e6ae1b0b8fcf5e772f56bd6')),
    'core/workspace/libgxtxt_workspace.so': (
        (9552864, '6947522d84952d70b81b187d09f0a149086feb31bdceca1bed11fec2760f8eeb'),
        (9557224, 'b165192e0628849c3df1dc5bea188f5c1020a538035ca0c3d008d2cce86cfefa')),
    'plugins/modules/plot.dataset/api/plot_dataset_v4_native3d.script_bridge_policy.json': (
        (122543, 'f55def5751372eb6263afb65a6d02be1c20ab522ef7977ea6f1538f5759a876f'),
        (165175, 'af844456072a3ee28187d180c51ef5f2ad39fc3ece5d46e2910458cc5680ef44')),
}
POLYNOMIAL_AUTHORITY_SELECTOR = (136998, '32d4fca0a9d4ecd6af65a1f2024e0ab956e0f1ea8dbd144832f2d17c09400b6b')


def _advance_viewer_source(path, installed):
    """Follow only the reviewed 5096615 predecessor to the installed Viewer."""
    transition = VIEWER_090_095_TRANSITIONS.get(path)
    if transition is None:
        return installed
    if transition[0] != installed:
        fail('The Viewer source differs from its exact reviewed predecessor')
    return transition[1]


def _check_same_inventory_closure(prior, active, read_framework, selector_pin, source_transitions):
    if prior.keys() != active.keys():
        fail('The historical Host or actor changed its installed file inventory')
    for path, row in prior.items():
        successor = active[path]
        if path == READ_SELECTOR_SOURCE:
            before = selector_pin
            after = (successor['size'], successor['sha256'])
        elif path in source_transitions:
            before, after = source_transitions[path]
        else:
            if row != successor:
                fail('An installed source changed outside the qualified historical transition')
            continue
        if (row != dict(path=path, size=before[0], sha256=before[1])
                or successor != dict(path=path, size=after[0], sha256=after[1])):
            fail('The Host or actor differs from its exact reviewed historical transition')
        read_framework(path, *after)


def _check_recent_closure(prior, active, read_framework, original_catalog):
    """Authenticate exact files changed since these two known package revisions."""
    if prior.keys() != active.keys():
        fail('The historical Host or actor changed its installed file inventory')
    split = original_catalog == KOREN_SPLIT_INSPECTOR_CATALOG
    for path, row in prior.items():
        successor = active[path]
        if path == READ_SELECTOR_SOURCE:
            before = SPLIT_INSPECTOR_SELECTOR if split else POLYNOMIAL_AUTHORITY_SELECTOR
            # The active manifest independently pins the selector that reads it.
            after = (successor['size'], successor['sha256'])
        elif path in VIEWER_HISTORY_TRANSITIONS:
            before, after = VIEWER_HISTORY_TRANSITIONS[path]
            after = _advance_viewer_source(path, after)
        elif split and path == PREFIX_ACTOR_SOURCE:
            before, after = PREFIX_ACTOR_TRANSITION
        else:
            if row != successor:
                fail('An installed source changed outside the qualified historical transition')
            continue
        if (row != dict(path=path, size=before[0], sha256=before[1])
                or successor != dict(path=path, size=after[0], sha256=after[1])):
            fail('The Host or actor differs from its exact reviewed historical transition')
        read_framework(path, *after)


def _rebind_polynomial_numeric_authority(manifest, profile, original_backend, current_backend, read_framework,
                                        *, installed_origin=False, current_origin=False, parent_origin=False):
    """Reconcile only the sealed binding of the original Numeric operation."""
    path = 'plugins/modules/math.numeric/api/script_bridge_binding.py'
    before, after = PACKET_ORIGIN_PINS[path]
    previous_pin, current_pin = MATH_WORKSPACE_DECLARATION_TRANSITIONS[path]
    if previous_pin != after:
        fail('The reviewed original Numeric authority transitions are discontinuous')
    previous_pin, next_pin = KOREN_PARAMETER_SENSITIVITY_TRANSITIONS[path]
    if previous_pin != current_pin:
        fail('The Koren Study Numeric authority transition has no exact predecessor')
    installed_pin, current_pin = current_pin, next_pin
    operation, = manifest['operations']
    authority = operation['authority']
    delegate = profile['delegate']
    previous_pin = authority['implementation_sha256']
    old_rows = [row for row in original_backend['framework_files'] if row['path'] == path]
    new_rows = [row for row in current_backend['framework_files'] if row['path'] == path]
    expected_pin = after[1] if installed_origin else before[1]
    original_rows = [[dict(path=path, size=after[0], sha256=after[1])]]
    if not installed_origin:
        original_rows.append([dict(path=path, size=before[0], sha256=before[1])])
    if current_origin:
        expected_pin = installed_pin[1]
        original_rows = [[dict(path=path, size=installed_pin[0], sha256=installed_pin[1])]]
    if parent_origin:
        expected_pin = current_pin[1]
        original_rows = [[dict(path=path, size=current_pin[0], sha256=current_pin[1])]]
    if (previous_pin != expected_pin or delegate['entry_source_sha256'] != expected_pin
            or old_rows not in original_rows
            or new_rows != [dict(path=path, size=current_pin[0], sha256=current_pin[1])]):
        fail('The historical polynomial differs from its exact reviewed Numeric authority')
    read_framework(path, *current_pin)
    authority['implementation_sha256'] = current_pin[1]
    delegate['entry_source_sha256'] = current_pin[1]


def _project_source_transition(current, transitions, read_framework):
    projected = []
    checked = {}
    for row in current['framework_files']:
        path = row['path']
        transition = transitions.get(path)
        if transition is None:
            projected.append(row)
            continue
        before, after = transition
        if row != dict(path=path, size=after[0], sha256=after[1]):
            fail('An installed source differs from the exact reviewed postimage')
        checked[path] = read_framework(path, *after)
        projected.append(dict(path=path, size=before[0], sha256=before[1]))

    def read_transition(path, maximum, expected):
        if path not in checked:
            return read_framework(path, maximum, expected)
        if (maximum, expected) != transitions[path][0]:
            fail('The source transition differs from its reviewed preimage')
        return checked[path]

    return dict(current, framework_files=projected), read_transition


MANAGED_NOTEBOOK_LOADER = 'plugins/modules/viewer.mathematics_explorer/ui/mathematics_notebook_tk.tcl'
MANAGED_NOTEBOOK_HELPER = 'plugins/modules/viewer.mathematics_explorer/ui/mathematics_notebook_resources.tcl'
MANAGED_NOTEBOOK_HELPER_PIN = (25139, 'af48b350a619c303ef81950dba1299800eff6c4644cceb9bbdca1f5a305a6229')


def _check_managed_notebook_helper(current, read_framework):
    files = current['framework_files']
    loader = any(row['path'] == MANAGED_NOTEBOOK_LOADER for row in files)
    helper = [row for row in files if row['path'] == MANAGED_NOTEBOOK_HELPER]
    if loader:
        size, digest = MANAGED_NOTEBOOK_HELPER_PIN
        if helper != [dict(path=MANAGED_NOTEBOOK_HELPER, size=size, sha256=digest)]:
            fail('The managed notebook helper differs from the exact reviewed addition')
        read_framework(MANAGED_NOTEBOOK_HELPER, size, digest)
        return
    if helper:
        fail('The managed notebook helper requires its notebook loader')


KOREN_PARAMETER_STUDY_ADDITIONS = {'core/python/gxtxt_koren_parameter_study_v1.py': (12152, 'ea04143866af96b27effb3cf8f758a88e18f5b953a798d42212a2cfb56a00c9e'), 'plugins/models/function.koren_static_6bx7_v1/parameter_study_actor.json': (397, '471a27e4c4ba87145989a6a9a156610dbadbe962f799fb9e7378cbe586e3b985'), 'plugins/models/function.koren_static_6bx7_v1/study_koren_parameters_v1.m': (2241, '351e2d1559075ff209fc56be14392c39f026bf24c3c5fd1953e761d9c2a868f9')}


FUNCTION_BROWSER_RECONCILIATION63_ADDITIONS = {'core/python/gxtxt_core_mathematical_function_inspect_service.py': (4779, '0e1502bc3340b90bcd53686842a0a82875bfc048e5e8485ea7edb66e446eb2e6'), 'core/python/gxtxt_core_mathematical_function_inspect_service.script_bridge_policy.json': (3295, '837cd5eee0b6b1150a160f1805399dcaada1d2c07a71827961a928347ddabf92'), 'core/python/gxtxt_function_inspection_page_v1.py': (13098, '496586de391935e013508288c287edca4f579ee4179a3c1264fd4bf954f48d7b'), 'core/python/gxtxt_function_inspection_page_v1.script_bridge_policy.json': (18177, '690354cf45d62be307905c847b414da2db76592d650d407d61c458025454f2dc'), 'core/python/gxtxt_script_inspection.script_bridge_policy.json': (12799, '6c5817fe34f637ec81f96e166bf7aa515568548021ca90185c47af82e14624b5'), 'core/tcl/mathematical_function_browser_v1.script_bridge_policy.json': (68721, '8a3653ee6ce6407b4afe1c309bb03b20d543470566dd81eba8cc02729c8535e5'), 'core/tcl/mathematical_function_browser_v1.tcl': (36332, 'c0794bdce454b44a9dd63c20a2caf932bdba2db12f9fa03afe2e71962faf15e6')}


def _function_browser_reconciliation63_prior_membership(old, current, read_framework):
    additions = FUNCTION_BROWSER_RECONCILIATION63_ADDITIONS
    rows = current['framework_files']
    active = {row['path']: row for row in rows}
    if len(active) != len(rows):
        fail('The Function Browser closure has duplicate installed members')
    caller = 'core/tcl/mathematical_function_gui_v1.tcl'
    present = set(active).intersection(additions)
    if caller not in active:
        if present:
            fail('The Function Browser additions require their original Function GUI owner')
        return current
    if present != set(additions):
        fail('The Function Browser closure is missing an exact reviewed addition')
    for path, (size, digest) in additions.items():
        expected = (size, digest)
        for transitions in (FINITE_TERM_SELECTION_TRANSITIONS, M22_NATIVE_SAMPLE_TRANSITIONS, PIECEWISE_PRODUCT_SCALE_TRANSITIONS):
            if path in transitions:
                before, after = transitions[path]
                if before != expected:
                    fail('The Function Browser source transition lacks its exact preimage')
                expected = after
        size, digest = expected
        if active[path] != dict(path=path, size=size, sha256=digest):
            fail('The Function Browser addition differs from its exact reviewed source')
        read_framework(path, size, digest)
    previous = {row['path'] for row in old['framework_files']}
    inherited = previous.intersection(additions)
    if inherited and inherited != set(additions):
        fail('The historical Function Browser closure has partial reviewed additions')
    if not inherited:
        # Other unexpected members remain present for the original strict
        # historical membership and source-transition checks below.
        return dict(current, framework_files=[row for row in rows if row['path'] not in additions])
    return current

NAMESPACE_CSV_SESSION85E_ADDITIONS = {'core/tcl/portable_namespace_v1.tcl': (20800, '1274b9444887a1186e18895063273bcecb0f05a8627a460c0bb9ba299105e67c'), 'core/tcl/portable_namespace_replacement.tcl': (21627, '610972d48078d3783183f9204262454e53d0bd53a4971dcae74af9eeca49f4c8'), 'app/gui/portable_namespace_gui.tcl': (12920, '0afa26e444581995e09e916d767b02c733808a5cdbce27d631c14185c9ff6d6b'), 'app/gui/portable_namespace_worker.tcl': (2760, 'bb1c70136cab18617fa541d1a1458d936647cdfa818bfe9c2681cc9a573e568d')}


def _namespace_csv_session85e_prior_membership(old, current, read_framework):
    additions = NAMESPACE_CSV_SESSION85E_ADDITIONS
    rows = current['framework_files']
    active = {row['path']: row for row in rows}
    if len(active) != len(rows):
        fail('The Namespace closure has duplicate installed members')
    required = {p for p in additions if p.startswith('core/tcl/')} if 'core/tcl/portable_resource_api_v1.tcl' in active else set()
    if 'gxtxt_pipeline.tcl' in active:
        required |= {p for p in additions if p.startswith('app/gui/')}
    present = set(active).intersection(additions)
    if present != required:
        fail('The Namespace closure differs from its exact caller dependencies')
    for path in sorted(required):
        size, digest = additions[path]
        if active[path] != dict(path=path, size=size, sha256=digest):
            fail('A Namespace addition differs from its reviewed source')
        read_framework(path, size, digest)
    previous = {row['path'] for row in old['framework_files']}
    inherited = previous.intersection(additions)
    if inherited and inherited != required:
        fail('The historical Namespace closure has partial additions')
    if not inherited:
        # Leave any other unexpected member for the original exact set checks.
        return dict(current, framework_files=[row for row in rows if row['path'] not in required])
    return current

PROJECT_TRANSFER_HELPER = ('core/python/session_portable_transfer_v1.py', 13013, 'ff688289a6810d8c25e8c1f64db46478fd05a8a40e79d5dcaacfeedea8a23b3c')

def _prior_project_transfer_members(old, current, read_framework):
    path, size, digest = PROJECT_TRANSFER_HELPER
    callers = {'core/python/gxtxt_job_supervisor.py', 'core/python/project_transactions.py',
               'core/python/session_portable_v1.py', 'core/python/dataset_authority.py'}
    rows = current['framework_files']
    active = {row['path']: row for row in rows}
    if len(rows) != len(active):
        fail('The Project transfer closure has duplicate members')
    required = not callers.isdisjoint(active)
    if (path in active) != required:
        fail('The Project transfer dependency differs from the installed callers')
    if required:
        if active[path] != dict(path=path, size=size, sha256=digest):
            fail('The Session transfer helper differs from the registered source')
        read_framework(path, size, digest)
        if not any(row['path'] == path for row in old['framework_files']):
            return dict(current, framework_files=[row for row in rows if row['path'] != path])
    return current

FINITE_TERM_SELECTION_MEMBERS = {'core/python/gxtxt_finite_function_evaluation_v1.py': ({'path': 'core/python/gxtxt_finite_term_evaluation_v1.py', 'size': 6644, 'sha256': '0332f5abedd1d3d2714c90931d0e06e68d4b9f10df2f26f631f9121a151ac094'},), 'core/python/gxtxt_installed_provider_context_v1.py': ({'path': 'core/mathematics/finite_term_selection_v1.py', 'size': 1712, 'sha256': '0e42090e7430f3cc4000a06e5f568af3d81396de0e159e81f52d89e068406b22'}, {'path': 'core/mathematics/runtime/finite_term_selection_wire_v1.schema.json', 'size': 8377, 'sha256': 'a8ae1c35988f46a1a063147e7f9b6a8883b176a60d169329c1f6da2731764b99'}), 'core/python/gxtxt_function_object_host_v1.py': ({'path': 'core/mathematics/finite_family_algebra_v1.py', 'size': 7519, 'sha256': '7505d9409b57a51f6fc66250c20dd8859c84c60fea74fb25562c4d7b77164152'}, {'path': 'core/mathematics/finite_family_transforms_v1.py', 'size': 11179, 'sha256': 'f8773150599977b68fbedc9f37682c44194d099ac90a171c0a41da349c914dd9'}, {'path': 'core/mathematics/ast_lexical_algebra_v1.py', 'size': 10461, 'sha256': 'b75b3855e5a9c9f7d69384a125e07e64e6f8257a9824041144635de1d51867c3'}, {'path': 'core/mathematics/ast_lexical_transforms_v1.py', 'size': 9325, 'sha256': 'b6e639de40e51060768e8a95d8c827505c292175ff14ef49c8f27906939b8153'})}

def check_release_closure(old, current, original_catalog, read_framework, *, host=False):
    read_framework = _release_evidence_reader(read_framework)
    if _mp019_actor_closure(old, current, original_catalog, read_framework):
        return
    if current.get('runtime_policy') == 'configured-external-runtime.v1':
        catalog = json.loads(read_framework('core/mathematics/runtime/catalog.json',2097152,None))
        _,_,paths,proof_reader=_portable_legacy_view(catalog,read_framework)
        deployment=_mp019_deployment(catalog)
        candidates=[]
        for path, (_,digest,limit,kind) in paths.items():
            if kind!='backend':
                continue
            active_sha=deployment['backend_sha256'].get(digest)
            if active_sha is None:
                continue
            actual=json.loads(read_framework(path,limit,active_sha))
            if actual==current:
                predecessor=json.loads(proof_reader(path,limit,digest))
                if predecessor not in candidates:
                    candidates.append(predecessor)
        if len(candidates)!=1:
            fail('Portable actor has no unique original execution closure')
        return check_release_closure(old,candidates[0],original_catalog,proof_reader,host=host)

    active = {row['path']: row for row in current['framework_files']}
    if len(active) != len(current['framework_files']):
        fail('The Function closure has duplicate installed members')
    previous = {row['path']: row for row in old['framework_files']}
    additions = [row for caller, rows in FINITE_TERM_SELECTION_MEMBERS.items()
                 for row in rows if caller in active]
    absent = set()
    for row in additions:
        path = row['path']
        installed = row
        if path == 'core/mathematics/ast_lexical_algebra_v1.py':
            prior_pin, active_pin = CUMULATIVE_M17_M22_TRANSITIONS[path]
            if (row['size'], row['sha256']) != prior_pin:
                fail('The original lexical owner differs from its exact reviewed source')
            installed = dict(path=path, size=active_pin[0], sha256=active_pin[1])
        archived = installed if original_catalog in (PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG) else row
        fit_transition = RETAINED_FITTER_PCHIP_TRANSITIONS.get(path)
        if fit_transition is not None:
            prior_pin, current_pin = fit_transition
            if (installed['size'], installed['sha256']) != prior_pin:
                fail('The original finite term source differs from its reviewed predecessor')
            installed = dict(path=path, size=current_pin[0], sha256=current_pin[1])
        if fit_transition is not None and original_catalog in (PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG):
            archived = installed
        next_fit_transition = RETAINED_FITTER_PAIR_EXTREMA_TRANSITIONS.get(path)
        if next_fit_transition is not None:
            prior_pin, current_pin = next_fit_transition
            if (installed['size'], installed['sha256']) != prior_pin:
                fail('The retained fitted model source differs from its predecessor')
            installed = dict(path=path, size=current_pin[0], sha256=current_pin[1])
        if next_fit_transition is not None and original_catalog in (PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG):
            archived = installed
        if active.get(path) != installed or (path in previous and previous[path] != archived):
            fail('A finite term dependency differs from its exact reviewed owner')
        read_framework(path, installed['size'], installed['sha256'])
        if path not in previous:
            absent.add(path)
    if absent:
        current = dict(current, framework_files=[row for row in current['framework_files']
                                                 if row['path'] not in absent])
    extrema = {'path': 'core/python/gxtxt_piecewise_extrema_v1.py', 'size': 11525, 'sha256': 'cce45a43ba56c112a0d0423e35daa1e32d624714a414ca314a4f199c9b7ab259'}
    path = extrema['path']
    if path in active and path not in previous:
        if not host or 'core/mathematics/piecewise_function_source_v1.py' not in previous or active[path] != extrema:
            fail('The bounded extrema owner differs from its exact reviewed source')
        read_framework(path, extrema['size'], extrema['sha256'])
        current = dict(current, framework_files=[row for row in current['framework_files'] if row['path'] != path])
    piecewise_addition = {'path': 'core/mathematics/piecewise_addition_v1.py', 'size': 13567, 'sha256': '39228b764ca1572a90be52259ea91289208374a6fd6163c257e919e4d1cca4f5'}
    path = piecewise_addition['path']
    if path in active and path not in previous:
        if (not host or 'core/mathematics/piecewise_function_source_v1.py' not in previous
                or active[path] != piecewise_addition):
            fail('The piecewise algebra addition differs from its exact reviewed Host owner')
        read_framework(path, piecewise_addition['size'], piecewise_addition['sha256'])
        current = dict(current, framework_files=[row for row in current['framework_files'] if row['path'] != path])
    piecewise_transform = {'path': 'core/mathematics/piecewise_product_scale_v1.py', 'size': 11291, 'sha256': '9adbf37425c34e3ef669884daf6514060473b9432a1eaf4b2fdcd92a480b011b'}
    path = piecewise_transform['path']
    if path in active and path not in previous:
        if (not host or 'core/mathematics/piecewise_function_source_v1.py' not in previous
                or active[path] != piecewise_transform):
            fail('The piecewise product and Scale owner differs from its exact reviewed Host owner')
        read_framework(path, piecewise_transform['size'], piecewise_transform['sha256'])
        current = dict(current, framework_files=[row for row in current['framework_files'] if row['path'] != path])
    current = _prior_project_transfer_members(old, current, read_framework)
    current = _namespace_csv_session85e_prior_membership(old, current, read_framework)
    current = _function_browser_reconciliation63_prior_membership(old, current, read_framework)
    addition = {'path': 'core/mathematics/ast_pointwise_subtraction_v1.py', 'size': 4590, 'sha256': 'c63485d4bc1be14fd153ce0b9ec5bdbec54082adacd71cf1aaf3f11d3e8ebc67'}
    current_rows = current['framework_files']
    added = [r for r in current_rows if r['path'] == addition['path']]
    requires_subtraction = any(r['path'] == 'core/mathematics/ast_pointwise_addition_v1.py' for r in current_rows)
    if added != ([addition] if requires_subtraction else []):
        fail('The installed scalar subtraction differs from its exact reviewed owner')
    if requires_subtraction:
        read_framework(addition['path'], addition['size'], addition['sha256'])
        if not any(r['path'] == addition['path'] for r in old['framework_files']):
            current = dict(current, framework_files=[r for r in current_rows if r['path'] != addition['path']])
    product_member = {'path': 'core/mathematics/ast_pointwise_multiply_v1.py', 'size': 4730, 'sha256': 'b24861d58d33ee2128189cdffe4b675a33d3b7be93a4c8107ca9a3e0674cb09a'}
    current_rows = current['framework_files']
    added = [r for r in current_rows if r['path'] == product_member['path']]
    requires_product = any(r['path'] == 'core/mathematics/ast_pointwise_addition_v1.py' for r in current_rows)
    if added != ([product_member] if requires_product else []):
        fail('The installed scalar product differs from its exact reviewed owner')
    if requires_product:
        read_framework(product_member['path'], product_member['size'], product_member['sha256'])
        if not any(r['path'] == product_member['path'] for r in old['framework_files']):
            current = dict(current, framework_files=[r for r in current_rows if r['path'] != product_member['path']])
    composition_member = {'path': 'core/mathematics/ast_scalar_composition_v1.py', 'size': 6107, 'sha256': 'd17a5867d5f9553ccb671fd7f9fabf1b751f3e52bc0d86ad36580108e1372aab'}
    composition_rows = current['framework_files']
    has_composition = [row for row in composition_rows if row['path'] == composition_member['path']]
    uses_guarded_scalar = any(row['path'] == 'core/mathematics/ast_scalar_quotient_v1.py' for row in composition_rows)
    if has_composition != ([composition_member] if uses_guarded_scalar else []):
        fail('The scalar composition owner differs from its exact reviewed source')
    if uses_guarded_scalar:
        read_framework(composition_member['path'], composition_member['size'], composition_member['sha256'])
        if not any(row['path'] == composition_member['path'] for row in old['framework_files']):
            current = dict(current, framework_files=[
                row for row in composition_rows if row['path'] != composition_member['path']])
    reviewed = [{'path': 'core/mathematics/ast_scalar_integer_power_v1.py', 'size': 1667, 'sha256': 'a19455dbda400152656038a6d81c817389c83b9f7cb337952656cc10cb968cec'}, {'path': 'core/mathematics/ast_scalar_quotient_v1.py', 'size': 5122, 'sha256': '59bb139ef05f47bd4fea3fa84b086e24b20aefd5311a98155cdc333266abe229'}]
    new_paths = {row['path'] for row in reviewed}
    current_rows = current['framework_files']
    present = [row for row in current_rows if row['path'] in new_paths]
    uses_ast = any(row['path'] == 'core/mathematics/ast_pointwise_addition_v1.py' for row in current_rows)
    if present != (reviewed if uses_ast else []):
        fail('The registered scalar operation modules differ from their reviewed sources')
    if uses_ast:
        for row in reviewed:
            read_framework(row['path'], row['size'], row['sha256'])
        old_paths = {r['path'] for r in old['framework_files']}
        current = dict(current, framework_files=[r for r in current_rows if r['path'] not in new_paths or r['path'] in old_paths])
    # The additive Study never changes the authenticated historical fixed actor.
    active_rows = current['framework_files']
    additions = KOREN_PARAMETER_STUDY_ADDITIONS
    koren_host = 'core/python/gxtxt_koren_static_host_v1.py'
    original_rows = {row['path'] for row in old['framework_files']}
    present = [row for row in active_rows if row['path'] in additions]
    if present and not original_rows.intersection(additions):
        if (not host or koren_host not in original_rows
                or len(present) != len(additions)
                or {row['path'] for row in present} != additions.keys()
                or any((row['size'], row['sha256']) != additions[row['path']] for row in present)):
            fail('The Koren Study additions differ from the qualified historical Host transition')
        for row in present:
            read_framework(row['path'], row['size'], row['sha256'])
        current = dict(current, framework_files=[row for row in active_rows if row['path'] not in additions])
    _check_managed_notebook_helper(current, read_framework)
    # The derivative compiler and its numerical adapter are exclusive to the piecewise provider.
    # Authenticate current additions before projecting prior value-only closure membership.
    derivative_sources = {'core/mathematics/piecewise_derivative_program_v1.py': (14428, '79682d43f607533adb311224d147497aa1a8701904d35f96d7893a67fa13c2fe'), 'core/python/gxtxt_piecewise_derivative_v1.py': (11958, 'e4aff7e21e47fec2359eb0b0b7303545056d762b77211ff8aedab3fdd9ef6659')}
    old_members = {row['path'] for row in old['framework_files']}
    additions = [row for row in current['framework_files'] if row['path'] in derivative_sources]
    if additions and not old_members.intersection(derivative_sources):
        if len(additions) != len(derivative_sources) or any(
                (row['size'], row['sha256']) != derivative_sources[row['path']] for row in additions):
            fail('The piecewise derivative closure differs from its reviewed source additions')
        for row in additions:
            read_framework(row['path'], row['size'], row['sha256'])
        current = dict(current, framework_files=[r for r in current['framework_files'] if r['path'] not in derivative_sources])
    # Authenticate each installed postimage before evaluating older source bindings.
    for predecessor, transition in ((PRE_EDITORIAL_95C8_CATALOG, EDITORIAL_95C8_TRANSITIONS),
                                    (PRE_STORED_FIT_SHAPE_CATALOG, STORED_FIT_SHAPE_TRANSITIONS),
                                    (PRE_PLOT_API_INFO_CATALOG, PLOT_API_INFO_TRANSITIONS),
                                    (PRE_GENERATOR_PLOT_CATALOG, GENERATOR_PLOT_TRANSITIONS),
                                    (PRE_MANUALS_98E7_CATALOG, MANUALS_98E7_TRANSITIONS),
                                    (PRE_CURVE_CANCEL_GUIDE_CATALOG, CURVE_CANCEL_GUIDE_TRANSITIONS),
                                    (PRE_WORKSPACE_CURVE_CATALOG, WORKSPACE_CURVE_TRANSITIONS),
                                    (PRE_RELEASE012_GUARD_CATALOG, RELEASE012_GUARD_TRANSITIONS),
                                    (PRE_QUANTITY_EXP_STALE_CATALOG, QUANTITY_EXP_STALE_TRANSITIONS),
                                    (PRE_RESOURCE_JOB_LOCK_CATALOG, RESOURCE_JOB_LOCK_TRANSITIONS),
                                    (PRE_RAM_V2_CATALOG, RAM_V2_TRANSITIONS),
                                    (PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, EXTREMA_SINGLE_ADMISSION_TRANSITIONS),
                                    (PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, EXTREMA_LIFETIME_GRAPH_TRANSITIONS),
                                    (PRE_EXTREMA_RUNTIME_CATALOG, EXTREMA_RUNTIME_TRANSITIONS),
                                    (PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, RETAINED_FITTER_PAIR_EXTREMA_TRANSITIONS),
                                    (PRE_RETAINED_FITTER_PCHIP_CATALOG, RETAINED_FITTER_PCHIP_TRANSITIONS),
                                    (PRE_RELEASE_SCRIPT_CATALOG, RELEASE_SCRIPT_TRANSITIONS),
                                    (PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, FUNCTION_COPY_CATALOG_BOUND_TRANSITIONS),
                                    (PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, ARTICLE_OPERAND_PROTECTED_TRANSITIONS),
                                    (PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PIECEWISE_RESOURCE_STATUS_TRANSITIONS),
                                    (PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PIECEWISE_PRODUCT_DIAGNOSTIC_TRANSITIONS),
                                    (PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PIECEWISE_PRODUCT_SCALE_TRANSITIONS),
                                    (PRE_PIECEWISE_ADDITION_CATALOG, PIECEWISE_ADDITION_TRANSITIONS),
                                    (PRE_RETAINED_FIT_SNAPSHOT_CATALOG, RETAINED_FIT_SNAPSHOT_TRANSITIONS),
                                    (PRE_JOB_SETTINGS_READ_CATALOG, JOB_SETTINGS_READ_TRANSITIONS),
                                    (PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, FITTED_POLYNOMIAL_INTEGRAL_TRANSITIONS),
                                    (PRE_FITTED_PAIR_CHOOSER_CATALOG, FITTED_PAIR_CHOOSER_TRANSITIONS),
                                    (PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, FITTED_PAIR_INTERSECTIONS_TRANSITIONS),
                                    (PRE_FITTED_STUDY_ADOPTION_CATALOG, FITTED_STUDY_ADOPTION_TRANSITIONS),
                                    (PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, FITTED_POLYNOMIAL_STUDY_TRANSITIONS),
                                    (PRE_NAMED_MODEL_ENDPOINTS_CATALOG, NAMED_MODEL_ENDPOINTS_TRANSITIONS),
                                    (PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, RESULTS_WORKSPACE_GUIDES_TRANSITIONS),
                                    (PRE_WORKSPACE_CHOOSER_CATALOG, WORKSPACE_CHOOSER_TRANSITIONS),
                                    (PRE_M22_LIFETIME_CATALOG, M22_LIFETIME_TRANSITIONS),
                                    (PRE_M22_NATIVE_SAMPLE_CATALOG, M22_NATIVE_SAMPLE_TRANSITIONS),
                                    (PRE_CUMULATIVE_M17_M22_CATALOG, CUMULATIVE_M17_M22_TRANSITIONS),
                                    (PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, ALGEBRA_OPERAND_HISTORY_TRANSITIONS),
                                    (PRE_FINITE_TERM_SELECTION_CATALOG, FINITE_TERM_SELECTION_TRANSITIONS),
                                    (PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, MATH_GRAPH_PICK_VIEWPORT_TRANSITIONS),
                                    (PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_TRANSITIONS),
                                    (PRE_MATH_DOC_ALIAS169_CATALOG, MATH_DOC_ALIAS169_TRANSITIONS),
                                    (PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, NATIVE3D_TRUSTED_OS_MEMORY_TRANSITIONS),
                                    (PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, SCALAR_GUARDED_OPERATIONS_TRANSITIONS),
                                    (PRE_PREVIEW_SERIAL_F5DD_CATALOG, PREVIEW_SERIAL_F5DD_TRANSITIONS),
                                    (PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, EXPRESSION_SOURCE_CUSTODY_TRANSITIONS),
                                    (PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, WORKSPACE_WRITE_RECOVERY6386_TRANSITIONS),
                                    (PRE_SCALAR_AST_SUBTRACTION_CATALOG, SCALAR_AST_SUBTRACTION_TRANSITIONS),
                                    (PRE_MODULE_INVENTORY_F481_CATALOG, MODULE_INVENTORY_F481_TRANSITIONS),
                                    (PRE_PREVIEW_RELEASE_EAEF_CATALOG, PREVIEW_RELEASE_EAEF_TRANSITIONS),
                                    (PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PROJECT_SESSION_GUARDIAN1793_TRANSITIONS),
                                    (PRE_NAMESPACE_CSV_SESSION85E_CATALOG, NAMESPACE_CSV_SESSION85E_TRANSITIONS),
                                    (PRE_DATASET_PACKET02_30FB_CATALOG, DATASET_PACKET02_30FB_TRANSITIONS),
                                    (PRE_METADATA_OPENING_STATUS_C86_CATALOG, METADATA_OPENING_STATUS_C86_TRANSITIONS),
                                    (PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, FUNCTION_BROWSER_SESSION_CHOICE_CA4_TRANSITIONS),
                                    (PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, FUNCTION_BROWSER_RECONCILIATION63_TRANSITIONS),
                                    (PRE_STUDY_ILLUSTRATED_HELP_CATALOG, STUDY_ILLUSTRATED_HELP_TRANSITIONS),
                                    (PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, CURVEFIT_LEGEND_SAVE_GUARD_TRANSITIONS),
                                    (PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, CURVEFIT_ACCEPTED_HISTORY_RLC_TRANSITIONS),
                                    (PRE_RLC_ILLUSTRATED_HELP_CATALOG, RLC_ILLUSTRATED_HELP_TRANSITIONS),
                                    (PRE_NATIVE2D_STAR_MARKER_CATALOG, NATIVE2D_STAR_MARKER_TRANSITIONS),
                                    (PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, FOURIER_ILLUSTRATED_HELP_TRANSITIONS),
                                    (PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, BRIDGE_CATALOG_RETIREMENT_TRANSITIONS),
                                    (PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, FOURIER_ALGEBRA_OBSERVATION_ACF_TRANSITIONS),
                                    (PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, FOREGROUND_WATCH_CAD_EAB_TRANSITIONS),
                                    (PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, CSV_SINGLE_ACQUISITION_D54_TRANSITIONS),
                                    (PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, SPECTROSCOPY_OWNER_137_141_144_07C_TRANSITIONS),
                                    (PRE_CATALOG_SAME_BUFFER_7B_CATALOG, CATALOG_SAME_BUFFER_7B_TRANSITIONS),
                                    (PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, VIEWER_CATALOG_ICON_D0DF_TRANSITIONS),
                                    (PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, ADOPTED_PREVIEW_RECEIPT_TRANSITIONS),
                                    (PRE_MATH_WORKSPACE_DIRTY_CATALOG, MATH_WORKSPACE_DIRTY_TRANSITIONS),
                                    (PRE_MATH_CALCULATION_CLOSE_CATALOG, MATH_CALCULATION_CLOSE_TRANSITIONS),
                                    (PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, STORED_FOURIER_GRAPH_CURRENT_TRANSITIONS),
                                    (PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, CANCELLED_PREVIEW_BRIDGE_TRANSITIONS),
                                    (PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, SESSION_INSPECTION_PAYLOAD_SINGLE_READ_TRANSITIONS),
                                    (PRE_ORDERED_PLACEMENT_DAAA_CATALOG, ORDERED_PLACEMENT_DAAA_TRANSITIONS),
                                    (PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, ADVISORY_CLOSE_FOREGROUND_TRANSITIONS),
                                    (PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, SCIENTIFIC_READ_RESOURCE_LOADER_TRANSITIONS),
                                    (PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, GROUP_READ_MOVE_AFTER_PREVIEW_TRANSITIONS),
                                    (PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_TRANSITIONS),
                                    (PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, DISK_CACHE_UNLIMITED_DEFAULTS_TRANSITIONS),
                                    (PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, STRUCTURAL_WORKER_OS_MEMORY_TRANSITIONS),
                                    (PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, TABLE_PAGES_ON_GROUP_CLICK_TRANSITIONS),
                                    (PRE_GROUP_ROW_DRAG_CATALOG, GROUP_ROW_DRAG_TRANSITIONS),
                                    (PRE_DATASET_READ_BUDGET_CATALOG, DATASET_READ_BUDGET_TRANSITIONS),
                                    (PRE_BROWSER_SCIENTIFIC_READ_CATALOG, BROWSER_SCIENTIFIC_READ_TRANSITIONS),
                                    (PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, FUNCTION_READINESS_DIAGNOSTIC_TRANSITIONS),
                                    (PRE_RETAINED_FUNCTION_GRAPH_CATALOG, RETAINED_FUNCTION_GRAPH_TRANSITIONS),
                                    (PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, ALGEBRA_PUBLICATION_GUIDE_TRANSITIONS),
                                    (PRE_ALGEBRA_OPERAND_REVISION_CATALOG, ALGEBRA_OPERAND_REVISION_TRANSITIONS),
                                    (PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, RETAINED_SCHEMA_SNAPSHOT_TRANSITIONS),
                                    (PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, JOB05_POLYNOMIAL_EXECUTION_TRANSITIONS),
                                    (PRE_MATH_WORKSPACE_TRANSITION_CATALOG, MATH_WORKSPACE_TRANSITION_TRANSITIONS),
                                    (PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, FUNCTION_VIEWER_LATEX_COPY_TRANSITIONS),
                                    (PRE_THYRATRON_CREATION_CATALOG, THYRATRON_CREATION_TRANSITIONS),
                                    (PRE_THYRATRON_CANVAS_CATALOG, THYRATRON_CANVAS_TRANSITIONS),
                                    (PRE_THYRATRON_FORMAL_CHART_CATALOG, THYRATRON_FORMAL_CHART_TRANSITIONS),
                                    (PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, KOREN_PARAMETER_SENSITIVITY_TRANSITIONS),
                                    (PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, RATIONAL_QUOTIENT_TRANSFER_TRANSITIONS),
                                    (PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, RATIONAL_PARALLEL_TRANSFER_TRANSITIONS),
                                    (PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_TRANSITIONS),
                                    (PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PIECEWISE_DERIVATIVE_ALGEBRA_TRANSITIONS),
                                    (PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG, PIECEWISE_ORDINARY_DERIVATIVE_TRANSITIONS),
                                    (PRE_C111_LAYOUT_CATALOG, C111_LAYOUT_TRANSITIONS),
                                    (PRE_FINITE_HISTORICAL_ACTOR_CATALOG, FINITE_HISTORICAL_ACTOR_TRANSITIONS),
                                    (PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG, SERIES_HISTORICAL_UNIT_REPAIR_TRANSITIONS),
                                    (PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG, PIECEWISE_HISTORICAL_UNIT_EVALUATION_TRANSITIONS),
                                    (PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG, RETAINED_POLYNOMIAL_TANGENTS_TRANSITIONS),
                                    (PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG, RETAINED_POLYNOMIAL_SAMPLED_SLOPES_TRANSITIONS),
                                    (PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG, FITTER_FUNCTION_READER_GUIDE_TRANSITIONS),
                                    (PRE_PYTHON_ARRAY_RANK_CATALOG, PYTHON_ARRAY_RANK_TRANSITIONS),
                                    (PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG, FITTER_NONPOLYNOMIAL_FEEDBACK_TRANSITIONS),
                                    (PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG, ELECTRONICS_QUANTITY_UNITS_TRANSITIONS),
                                    (PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG, ALGEBRA_SAMPLE_LAYOUT_TRANSITIONS),
                                    (PRE_SCALE5000_PREVIEW_HANDLE_CATALOG, SCALE5000_PREVIEW_HANDLE_TRANSITIONS),
                                    (PRE_PYTHON_MASKED_COORDINATES_CATALOG, PYTHON_MASKED_COORDINATES_TRANSITIONS),
                                    (PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG, PHYSICAL_FUNCTION_GRAPHS_TRANSITIONS),
                                    (PRE_POINTWISE_EVALUATION_CATALOG, POINTWISE_EVALUATION_TRANSITIONS),
                                    (PRE_QUANTITY_SAMPLING_CATALOG, QUANTITY_SAMPLING_TRANSITIONS),
                                    (PRE_MIXED_POINTWISE_CATALOG, MIXED_POINTWISE_TRANSITIONS),
                                    (PRE_MATH_WORKSPACE_DECLARATION_CATALOG, MATH_WORKSPACE_DECLARATION_TRANSITIONS),
                                    (PRE_ACCEPTED_FIT_FUNCTION_CATALOG, ACCEPTED_FIT_FUNCTION_TRANSITIONS),
                                    (PRE_SPATIAL_ROLES_SI_CATALOG, SPATIAL_ROLES_SI_TRANSITIONS),
                                    (PRE_CSV_HEADER_VARIABLE_NAMES_CATALOG, CSV_HEADER_VARIABLE_NAMES_TRANSITIONS),
                                    (PRE_CURVE_SOURCE_ROLE_PROJECTION_CATALOG, CURVE_SOURCE_ROLE_PROJECTION_TRANSITIONS),
                                    (PRE_DATASET_NAMESPACE_DRAG_CATALOG, DATASET_NAMESPACE_DRAG_TRANSITIONS),
                                    (PRE_HMS_CSV_OWNER_CATALOG, HMS_CSV_OWNER_TRANSITIONS),
                                    (PRE_WORKSHEET_TABLE_SELECTION_CATALOG, WORKSHEET_TABLE_SELECTION_TRANSITIONS),
                                    (PRE_ALGEBRA_DEPENDENCY_SCAN_CATALOG, ALGEBRA_DEPENDENCY_SCAN_TRANSITIONS),
                                    (PRE_NATIVE3D_SCALAR_FONT_CATALOG, NATIVE3D_SCALAR_FONT_TRANSITIONS),
                                    (PRE_NATIVE3D_AXIS_UNICODE_CATALOG, NATIVE3D_AXIS_UNICODE_TRANSITIONS),
                                    (PRE_ALGEBRA_SCHEMA_REFERENCES_CATALOG, ALGEBRA_SCHEMA_REFERENCES_TRANSITIONS),
                                    (PRE_ALGEBRA_STEP_VIEWS_CATALOG, ALGEBRA_STEP_VIEWS_TRANSITIONS),
                                    (PRE_ALGEBRA_MANAGED_NOTEBOOK_CATALOG, ALGEBRA_MANAGED_NOTEBOOK_TRANSITIONS),
                                    (PRE_MATH_COMMAND_MAP_CATALOG, MATH_COMMAND_MAP_TRANSITIONS),
                                    (PRE_DATASET_XYZ_PREVIEW_CATALOG, DATASET_XYZ_PREVIEW_TRANSITIONS),
                                    (PRE_PLOT_V3_FIRST_SCENE_CATALOG, PLOT_V3_FIRST_SCENE_TRANSITIONS),
                                    (PRE_WELCH_VARIANT_GRAPHICS_CATALOG, WELCH_VARIANT_GRAPHICS_TRANSITIONS),
                                    (PRE_REGION_RASTER_DPI_CATALOG, REGION_RASTER_DPI_TRANSITIONS),
                                    (PRE_FITTER_CLOSE_SAVE_CATALOG, FITTER_CLOSE_SAVE_TRANSITIONS),
                                    (PRE_PLOT_AXIS_GLYPH_CATALOG, PLOT_AXIS_GLYPH_TRANSITIONS),
                                    (PRE_CANONICAL_GRID_VARIANT_CATALOG, CANONICAL_GRID_VARIANT_TRANSITIONS),
                                    (PRE_PORTABLE_GRAPH_EXPORT_CATALOG, PORTABLE_GRAPH_EXPORT_TRANSITIONS),
                                    (PRE_PLOTS_BASE_CONTEXT_CATALOG, PLOTS_BASE_CONTEXT_TRANSITIONS),
                                    (PRE_GENERIC_CSV_HEADERLESS_CATALOG, GENERIC_CSV_HEADERLESS_TRANSITIONS),
                                    (PRE_WORKBENCH_SAVED_VIEW_LAYERS_CATALOG, WORKBENCH_SAVED_VIEW_LAYERS_TRANSITIONS),
                                    (PRE_NATIVE3D_FIELD_ADMISSION_CATALOG, NATIVE3D_FIELD_ADMISSION_TRANSITIONS),
                                    (PRE_STUDIO_DATASET_BINDINGS_CATALOG, STUDIO_DATASET_BINDINGS_TRANSITIONS),
                                    (PRE_CIRCUIT_SWEEP_IDENTITIES_CATALOG, CIRCUIT_SWEEP_IDENTITIES_TRANSITIONS),
                                    (PRE_SECTION_PROFILE_REFRESH_CATALOG, SECTION_PROFILE_REFRESH_TRANSITIONS),
                                    (PRE_WORKSHEET_DRAFT_RECOVERY_CATALOG, WORKSHEET_DRAFT_RECOVERY_TRANSITIONS),
                                    (PRE_IMAGE_NAMED_HISTORY_CATALOG, IMAGE_NAMED_HISTORY_TRANSITIONS),
                                    (PRE_REGISTERED_FIT_WRITER_CATALOG, REGISTERED_FIT_WRITER_TRANSITIONS),
                                    (PRE_WORKSPACE_PROVIDER_OPEN_CATALOG, WORKSPACE_PROVIDER_OPEN_TRANSITIONS),
                                    (PRE_RATIONAL_POLE_SHAPE_CATALOG, RATIONAL_POLE_SHAPE_TRANSITIONS),
                                    (PRE_GRAPH_RERENDER_CATALOG, GRAPH_RERENDER_TRANSITIONS),
                                    (PRE_XAS_PUBLICATION_CATALOG, XAS_PUBLICATION_TRANSITIONS),
                                    (PRE_IR_RUNTIME_BINDINGS_CATALOG, IR_RUNTIME_BINDINGS_TRANSITIONS),
                                    (PRE_SPICE_OPTIONAL_DATASET_CATALOG, SPICE_OPTIONAL_DATASET_TRANSITIONS),
                                    (PRE_FFT_TEMPORAL_CONFIGURATION_CATALOG, FFT_TEMPORAL_CONFIGURATION_TRANSITIONS),
                                    (PRE_IR_WORKSPACE_FOCUS_CATALOG, IR_WORKSPACE_FOCUS_TRANSITIONS),
                                    (PRE_VIEWER_MANAGER_TITLE_WIDTH_CATALOG, VIEWER_MANAGER_TITLE_WIDTH_TRANSITIONS),
                                    (PRE_SPICE_SESSION_INPUTS_CATALOG, SPICE_SESSION_INPUTS_TRANSITIONS),
                                    (PRE_REPEATABLE_ROW_LIMITS_CATALOG, REPEATABLE_ROW_LIMITS_TRANSITIONS),
                                    (PRE_GROUPED_ROW_SELECTION_CATALOG, GROUPED_ROW_SELECTION_TRANSITIONS),
                                    (PRE_JOIN_RUN_PUBLICATION_CATALOG, JOIN_RUN_PUBLICATION_TRANSITIONS),
                                    (PRE_F1_SOURCE_CLOSURE_CATALOG, F1_SOURCE_CLOSURE_TRANSITIONS),
                                    (PRE_QUADRATIC_VIEWER_CATALOG, QUADRATIC_VIEWER_TRANSITIONS),
                                    (PRE_FORMAL_VARIATIONAL_CATALOG, FORMAL_VARIATIONAL_TRANSITIONS),
                                    (PRE_UML_DRAFT_STATUS_CATALOG, UML_DRAFT_STATUS_TRANSITIONS),
                                    (PRE_COMPACT_FUNCTION_HEADER_CATALOG, COMPACT_FUNCTION_HEADER_TRANSITIONS),
                                    (PRE_DECLARED_LEGENDRE_CATALOG, DECLARED_LEGENDRE_TRANSITIONS),
                                    (PRE_HISTORICAL_INSPECTION_CATALOG, HISTORICAL_INSPECTION_TRANSITIONS),
                                    (PRE_LAPLACE_PULSE_CATALOG, LAPLACE_PULSE_TRANSITIONS),
                                    (PRE_NATIVE_LEGEND_CATALOG, NATIVE_LEGEND_TRANSITIONS),
                                    (PRE_FOURIER_PROVIDER_CATALOG, FOURIER_PROVIDER_TRANSITIONS),
                                    (PRE_FORMULA_SNIPPET_CATALOG, FORMULA_SNIPPET_TRANSITIONS),
                                    (PRE_ARTICLE_INSERT_CATALOG, ARTICLE_INSERT_TRANSITIONS),
                                    (PRE_LAPLACE_PUBLIC_CATALOG, LAPLACE_PUBLIC_TRANSITIONS),
                                    (PRE_JOB05_VIEWER_UNIT_CATALOG, JOB05_VIEWER_UNIT_TRANSITIONS),
                                    (PRE_FOURIER_GRID_CATALOG, FOURIER_GRID_TRANSITIONS),
                                    (PRE_CRYSTAL_SOURCE_BINDING_CATALOG, CRYSTAL_SOURCE_BINDING_TRANSITIONS),
                                    (PRE_WARM_GRAPH_DISCOVERY_CATALOG, WARM_GRAPH_DISCOVERY_TRANSITIONS),
                                    (PRE_TRIG_ANGLE_UNITS_CATALOG, TRIG_ANGLE_UNITS_TRANSITIONS),
                                    (PRE_NATIVE3D_FIRST_STORE_CATALOG, NATIVE3D_FIRST_STORE_TRANSITIONS),
                                    (PRE_PLOT_FAILURE_RECEIPT_CATALOG, PLOT_FAILURE_RECEIPT_TRANSITIONS),
                                    (PRE_WORKSHEET_118_124_CATALOG, WORKSHEET_118_124_TRANSITIONS),
                                    (PRE_RUNTIME_CONTRACTS_CATALOG, RUNTIME_CONTRACTS_TRANSITIONS),
                                    (PRE_LIBRARY_STRUCTURE_CATALOG, LIBRARY_STRUCTURE_TRANSITIONS),
                                    (PRE_PROTECTED_HISTORY_CATALOG, PROTECTED_HISTORY_TRANSITIONS),
                                    (PRE_WORKSHEET_EM_CATALOG, WORKSHEET_EM_SOURCE_TRANSITIONS),
                                    (PRE_ANALYSIS_VIEWERS_CATALOG, ANALYSIS_VIEWER_SOURCE_TRANSITIONS)):
        if predecessor == PRE_ALGEBRA_MANAGED_NOTEBOOK_CATALOG:
            current = dict(current, framework_files=[row for row in current['framework_files']
                           if row['path'] != MANAGED_NOTEBOOK_HELPER])
        current, read_framework = _project_source_transition(current, transition, read_framework)
        if original_catalog == predecessor:
            break
    _check_release_closure(old, current, original_catalog, read_framework, host=host)


def _check_release_closure(old, current, original_catalog, read_framework, *, host=False):
    """Check the reviewed Plot, profile, Session and Dataset operation transitions."""
    if original_catalog not in RELEASE_MANIFESTS:
        fail('The closure requires its exact original release catalog')
    shared_inspector_origin = original_catalog == KOREN_SHARED_INSPECTOR_CATALOG
    if shared_inspector_origin:
        original_catalog = APPLICATION_BEFORE_LEGEND_CATALOG
    ignored = {'framework_files', 'runtime_files'} if host else {'framework_files'}
    if (old.keys() != current.keys()
            or any(old[key] != current[key] for key in old.keys() - ignored)):
        fail('The historical installed runtime, environment or resolved functions changed')
    if host:
        old_runtime = old['runtime_files']
        if original_catalog in (PRE_EDITORIAL_95C8_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_RAM_V2_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_DOC_ALIAS169_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG, PRE_C111_LAYOUT_CATALOG, PRE_FINITE_HISTORICAL_ACTOR_CATALOG, PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG, PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG, PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG, PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG, PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG, PRE_PYTHON_ARRAY_RANK_CATALOG, PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG, PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG, PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG, PRE_SCALE5000_PREVIEW_HANDLE_CATALOG, PRE_PYTHON_MASKED_COORDINATES_CATALOG, PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG, PRE_POINTWISE_EVALUATION_CATALOG, PRE_QUANTITY_SAMPLING_CATALOG, PRE_MIXED_POINTWISE_CATALOG, PRE_MATH_WORKSPACE_DECLARATION_CATALOG, PRE_ACCEPTED_FIT_FUNCTION_CATALOG, PRE_SPATIAL_ROLES_SI_CATALOG, PRE_CSV_HEADER_VARIABLE_NAMES_CATALOG, PRE_CURVE_SOURCE_ROLE_PROJECTION_CATALOG, PRE_DATASET_NAMESPACE_DRAG_CATALOG, PRE_HMS_CSV_OWNER_CATALOG, PRE_WORKSHEET_TABLE_SELECTION_CATALOG, PRE_ALGEBRA_DEPENDENCY_SCAN_CATALOG, PRE_NATIVE3D_SCALAR_FONT_CATALOG, PRE_NATIVE3D_AXIS_UNICODE_CATALOG, PRE_ALGEBRA_SCHEMA_REFERENCES_CATALOG, PRE_ALGEBRA_STEP_VIEWS_CATALOG, PRE_ALGEBRA_MANAGED_NOTEBOOK_CATALOG, PRE_MATH_COMMAND_MAP_CATALOG, PRE_DATASET_XYZ_PREVIEW_CATALOG, PRE_PLOT_V3_FIRST_SCENE_CATALOG, PRE_WELCH_VARIANT_GRAPHICS_CATALOG, PRE_REGION_RASTER_DPI_CATALOG, PRE_FITTER_CLOSE_SAVE_CATALOG, PRE_PLOT_AXIS_GLYPH_CATALOG, PRE_CANONICAL_GRID_VARIANT_CATALOG, PRE_PORTABLE_GRAPH_EXPORT_CATALOG, PRE_PLOTS_BASE_CONTEXT_CATALOG, PRE_GENERIC_CSV_HEADERLESS_CATALOG, PRE_WORKBENCH_SAVED_VIEW_LAYERS_CATALOG, PRE_NATIVE3D_FIELD_ADMISSION_CATALOG, PRE_STUDIO_DATASET_BINDINGS_CATALOG, PRE_CIRCUIT_SWEEP_IDENTITIES_CATALOG, PRE_SECTION_PROFILE_REFRESH_CATALOG, PRE_WORKSHEET_DRAFT_RECOVERY_CATALOG, PRE_IMAGE_NAMED_HISTORY_CATALOG, PRE_REGISTERED_FIT_WRITER_CATALOG, PRE_WORKSPACE_PROVIDER_OPEN_CATALOG, PRE_RATIONAL_POLE_SHAPE_CATALOG, PRE_GRAPH_RERENDER_CATALOG, PRE_XAS_PUBLICATION_CATALOG, PRE_IR_RUNTIME_BINDINGS_CATALOG, PRE_SPICE_OPTIONAL_DATASET_CATALOG, PRE_FFT_TEMPORAL_CONFIGURATION_CATALOG, PRE_IR_WORKSPACE_FOCUS_CATALOG, PRE_VIEWER_MANAGER_TITLE_WIDTH_CATALOG, PRE_SPICE_SESSION_INPUTS_CATALOG, PRE_REPEATABLE_ROW_LIMITS_CATALOG, PRE_GROUPED_ROW_SELECTION_CATALOG, PRE_JOIN_RUN_PUBLICATION_CATALOG, PRE_F1_SOURCE_CLOSURE_CATALOG, PRE_QUADRATIC_VIEWER_CATALOG, PRE_FORMAL_VARIATIONAL_CATALOG, PRE_UML_DRAFT_STATUS_CATALOG, PRE_COMPACT_FUNCTION_HEADER_CATALOG, PRE_DECLARED_LEGENDRE_CATALOG, PRE_HISTORICAL_INSPECTION_CATALOG, PRE_LAPLACE_PULSE_CATALOG, PRE_NATIVE_LEGEND_CATALOG, PRE_FOURIER_PROVIDER_CATALOG, PRE_FORMULA_SNIPPET_CATALOG, PRE_ARTICLE_INSERT_CATALOG, PRE_LAPLACE_PUBLIC_CATALOG, PRE_JOB05_VIEWER_UNIT_CATALOG, PRE_FOURIER_GRID_CATALOG, PRE_CRYSTAL_SOURCE_BINDING_CATALOG, PRE_WARM_GRAPH_DISCOVERY_CATALOG, PRE_TRIG_ANGLE_UNITS_CATALOG, PRE_NATIVE3D_FIRST_STORE_CATALOG, PRE_PLOT_FAILURE_RECEIPT_CATALOG, PRE_WORKSHEET_118_124_CATALOG, PRE_RUNTIME_CONTRACTS_CATALOG, PRE_LIBRARY_STRUCTURE_CATALOG, PRE_PROTECTED_HISTORY_CATALOG, PRE_WORKSHEET_EM_CATALOG, PRE_ANALYSIS_VIEWERS_CATALOG, PRE_090_CATALOG, POLYNOMIAL_AUTHORITY_CATALOG, KOREN_SPLIT_INSPECTOR_CATALOG, C140_CATALOG, C141_CATALOG, C142_CATALOG, C143_CATALOG, C144_CATALOG, C145_CATALOG, C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
            expected_runtime = old_runtime
            if old_runtime[-len(HOST_RENDERER_RUNTIME):] != HOST_RENDERER_RUNTIME:
                fail('The historical Host runtime lost its exact renderer dependencies')
        else:
            expected_runtime = [*old_runtime, *HOST_RENDERER_RUNTIME]
        if current['runtime_files'] != expected_runtime:
            fail('The installed Host runtime differs from the reviewed renderer dependencies')
    prior, active = ({row['path']: row for row in record['framework_files']} for record in (old, current))
    if len(prior) != len(old['framework_files']) or len(active) != len(current['framework_files']):
        fail('The historical installed file inventory has duplicate paths')
    if original_catalog == PRE_EDITORIAL_95C8_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_EDITORIAL_95C8_SELECTOR, {})
        return
    if original_catalog == PRE_STORED_FIT_SHAPE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_STORED_FIT_SHAPE_SELECTOR, {})
        return
    if original_catalog == PRE_PLOT_API_INFO_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PLOT_API_INFO_SELECTOR, {})
        return
    if original_catalog == PRE_GENERATOR_PLOT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_GENERATOR_PLOT_SELECTOR, {})
        return
    if original_catalog == PRE_MANUALS_98E7_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MANUALS_98E7_SELECTOR, {})
        return
    if original_catalog == PRE_CURVE_CANCEL_GUIDE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CURVE_CANCEL_GUIDE_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSPACE_CURVE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSPACE_CURVE_SELECTOR, {})
        return
    if original_catalog == PRE_RELEASE012_GUARD_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RELEASE012_GUARD_SELECTOR, {})
        return
    if original_catalog == PRE_QUANTITY_EXP_STALE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_QUANTITY_EXP_STALE_SELECTOR, {})
        return
    if original_catalog == PRE_RESOURCE_JOB_LOCK_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RESOURCE_JOB_LOCK_SELECTOR, {})
        return
    if original_catalog == PRE_RAM_V2_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RAM_V2_SELECTOR, {})
        return
    if original_catalog == PRE_EXTREMA_SINGLE_ADMISSION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_EXTREMA_SINGLE_ADMISSION_SELECTOR, {})
        return
    if original_catalog == PRE_EXTREMA_LIFETIME_GRAPH_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_EXTREMA_LIFETIME_GRAPH_SELECTOR, {})
        return
    if original_catalog == PRE_EXTREMA_RUNTIME_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_EXTREMA_RUNTIME_SELECTOR, {})
        return
    if original_catalog == PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RETAINED_FITTER_PAIR_EXTREMA_SELECTOR, {})
        return
    if original_catalog == PRE_RETAINED_FITTER_PCHIP_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RETAINED_FITTER_PCHIP_SELECTOR, {})
        return
    if original_catalog == PRE_RELEASE_SCRIPT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RELEASE_SCRIPT_SELECTOR, {})
        return
    if original_catalog == PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FUNCTION_COPY_CATALOG_BOUND_SELECTOR, {})
        return
    if original_catalog == PRE_ARTICLE_OPERAND_PROTECTED_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ARTICLE_OPERAND_PROTECTED_SELECTOR, {})
        return
    if original_catalog == PRE_PIECEWISE_RESOURCE_STATUS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PIECEWISE_RESOURCE_STATUS_SELECTOR, {})
        return
    if original_catalog == PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_SELECTOR, {})
        return
    if original_catalog == PRE_PIECEWISE_PRODUCT_SCALE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PIECEWISE_PRODUCT_SCALE_SELECTOR, {})
        return
    if original_catalog == PRE_PIECEWISE_ADDITION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PIECEWISE_ADDITION_SELECTOR, {})
        return
    if original_catalog == PRE_RETAINED_FIT_SNAPSHOT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RETAINED_FIT_SNAPSHOT_SELECTOR, {})
        return
    if original_catalog == PRE_JOB_SETTINGS_READ_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_JOB_SETTINGS_READ_SELECTOR, {})
        return
    if original_catalog == PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTED_POLYNOMIAL_INTEGRAL_SELECTOR, {})
        return
    if original_catalog == PRE_FITTED_PAIR_CHOOSER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTED_PAIR_CHOOSER_SELECTOR, {})
        return
    if original_catalog == PRE_FITTED_PAIR_INTERSECTIONS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTED_PAIR_INTERSECTIONS_SELECTOR, {})
        return
    if original_catalog == PRE_FITTED_STUDY_ADOPTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTED_STUDY_ADOPTION_SELECTOR, {})
        return
    if original_catalog == PRE_FITTED_POLYNOMIAL_STUDY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTED_POLYNOMIAL_STUDY_SELECTOR, {})
        return
    if original_catalog == PRE_NAMED_MODEL_ENDPOINTS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NAMED_MODEL_ENDPOINTS_SELECTOR, {})
        return
    if original_catalog == PRE_RESULTS_WORKSPACE_GUIDES_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RESULTS_WORKSPACE_GUIDES_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSPACE_CHOOSER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSPACE_CHOOSER_SELECTOR, {})
        return
    if original_catalog == PRE_M22_LIFETIME_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_M22_LIFETIME_SELECTOR, {})
        return
    if original_catalog == PRE_M22_NATIVE_SAMPLE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_M22_NATIVE_SAMPLE_SELECTOR, {})
        return
    if original_catalog == PRE_CUMULATIVE_M17_M22_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CUMULATIVE_M17_M22_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_OPERAND_HISTORY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_OPERAND_HISTORY_SELECTOR, {})
        return
    if original_catalog == PRE_FINITE_TERM_SELECTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FINITE_TERM_SELECTION_SELECTOR, {})
        return
    if original_catalog == PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MATH_GRAPH_PICK_VIEWPORT_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_SELECTOR, {})
        return
    if original_catalog == PRE_MATH_DOC_ALIAS169_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MATH_DOC_ALIAS169_SELECTOR, {})
        return
    if original_catalog == PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NATIVE3D_TRUSTED_OS_MEMORY_SELECTOR, {})
        return
    if original_catalog == PRE_SCALAR_GUARDED_OPERATIONS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SCALAR_GUARDED_OPERATIONS_SELECTOR, {})
        return
    if original_catalog == PRE_PREVIEW_SERIAL_F5DD_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PREVIEW_SERIAL_F5DD_SELECTOR, {})
        return
    if original_catalog == PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_EXPRESSION_SOURCE_CUSTODY_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSPACE_WRITE_RECOVERY6386_SELECTOR, {})
        return
    if original_catalog == PRE_SCALAR_AST_SUBTRACTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SCALAR_AST_SUBTRACTION_SELECTOR, {})
        return
    if original_catalog == PRE_MODULE_INVENTORY_F481_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MODULE_INVENTORY_F481_SELECTOR, {})
        return
    if original_catalog == PRE_PREVIEW_RELEASE_EAEF_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PREVIEW_RELEASE_EAEF_SELECTOR, {})
        return
    if original_catalog == PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PROJECT_SESSION_GUARDIAN1793_SELECTOR, {})
        return
    if original_catalog == PRE_NAMESPACE_CSV_SESSION85E_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NAMESPACE_CSV_SESSION85E_SELECTOR, {})
        return
    if original_catalog == PRE_DATASET_PACKET02_30FB_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_DATASET_PACKET02_30FB_SELECTOR, {})
        return
    if original_catalog == PRE_METADATA_OPENING_STATUS_C86_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_METADATA_OPENING_STATUS_C86_SELECTOR, {})
        return
    if original_catalog == PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_SELECTOR, {})
        return
    if original_catalog == PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FUNCTION_BROWSER_RECONCILIATION63_SELECTOR, {})
        return
    if original_catalog == PRE_STUDY_ILLUSTRATED_HELP_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_STUDY_ILLUSTRATED_HELP_SELECTOR, {})
        return
    if original_catalog == PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CURVEFIT_LEGEND_SAVE_GUARD_SELECTOR, {})
        return
    if original_catalog == PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_SELECTOR, {})
        return
    if original_catalog == PRE_RLC_ILLUSTRATED_HELP_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RLC_ILLUSTRATED_HELP_SELECTOR, {})
        return
    if original_catalog == PRE_NATIVE2D_STAR_MARKER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NATIVE2D_STAR_MARKER_SELECTOR, {})
        return
    if original_catalog == PRE_FOURIER_ILLUSTRATED_HELP_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FOURIER_ILLUSTRATED_HELP_SELECTOR, {})
        return
    if original_catalog == PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_BRIDGE_CATALOG_RETIREMENT_SELECTOR, {})
        return
    if original_catalog == PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_SELECTOR, {})
        return
    if original_catalog == PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FOREGROUND_WATCH_CAD_EAB_SELECTOR, {})
        return
    if original_catalog == PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CSV_SINGLE_ACQUISITION_D54_SELECTOR, {})
        return
    if original_catalog == PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_SELECTOR, {})
        return
    if original_catalog == PRE_CATALOG_SAME_BUFFER_7B_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CATALOG_SAME_BUFFER_7B_SELECTOR, {})
        return
    if original_catalog == PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_VIEWER_CATALOG_ICON_D0DF_SELECTOR, {})
        return
    if original_catalog == PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ADOPTED_PREVIEW_RECEIPT_SELECTOR, {})
        return
    if original_catalog == PRE_MATH_WORKSPACE_DIRTY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MATH_WORKSPACE_DIRTY_SELECTOR, {})
        return
    if original_catalog == PRE_MATH_CALCULATION_CLOSE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MATH_CALCULATION_CLOSE_SELECTOR, {})
        return
    if original_catalog == PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_STORED_FOURIER_GRAPH_CURRENT_SELECTOR, {})
        return
    if original_catalog == PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CANCELLED_PREVIEW_BRIDGE_SELECTOR, {})
        return
    if original_catalog == PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_SELECTOR, {})
        return
    if original_catalog == PRE_ORDERED_PLACEMENT_DAAA_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ORDERED_PLACEMENT_DAAA_SELECTOR, {})
        return
    if original_catalog == PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ADVISORY_CLOSE_FOREGROUND_SELECTOR, {})
        return
    if original_catalog == PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_SELECTOR, {})
        return
    if original_catalog == PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_SELECTOR, {})
        return
    if original_catalog == PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_SELECTOR, {})
        return
    if original_catalog == PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_SELECTOR, {})
        return
    if original_catalog == PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_STRUCTURAL_WORKER_OS_MEMORY_SELECTOR, {})
        return
    if original_catalog == PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_TABLE_PAGES_ON_GROUP_CLICK_SELECTOR, {})
        return
    if original_catalog == PRE_GROUP_ROW_DRAG_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_GROUP_ROW_DRAG_SELECTOR, {})
        return
    if original_catalog == PRE_DATASET_READ_BUDGET_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_DATASET_READ_BUDGET_SELECTOR, {})
        return
    if original_catalog == PRE_BROWSER_SCIENTIFIC_READ_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_BROWSER_SCIENTIFIC_READ_SELECTOR, {})
        return
    if original_catalog == PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FUNCTION_READINESS_DIAGNOSTIC_SELECTOR, {})
        return
    if original_catalog == PRE_RETAINED_FUNCTION_GRAPH_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RETAINED_FUNCTION_GRAPH_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_PUBLICATION_GUIDE_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_OPERAND_REVISION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_OPERAND_REVISION_SELECTOR, {})
        return
    if original_catalog == PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RETAINED_SCHEMA_SNAPSHOT_SELECTOR, {})
        return
    if original_catalog == PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_JOB05_POLYNOMIAL_EXECUTION_SELECTOR, {})
        return
    if original_catalog == PRE_MATH_WORKSPACE_TRANSITION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MATH_WORKSPACE_TRANSITION_SELECTOR, {})
        return
    if original_catalog == PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FUNCTION_VIEWER_LATEX_COPY_SELECTOR, {})
        return
    if original_catalog == PRE_THYRATRON_CREATION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_THYRATRON_CREATION_SELECTOR, {})
        return
    if original_catalog == PRE_THYRATRON_CANVAS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_THYRATRON_CANVAS_SELECTOR, {})
        return
    if original_catalog == PRE_THYRATRON_FORMAL_CHART_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_THYRATRON_FORMAL_CHART_SELECTOR, {})
        return
    if original_catalog == PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_KOREN_PARAMETER_SENSITIVITY_SELECTOR, {})
        return
    if original_catalog == PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RATIONAL_QUOTIENT_TRANSFER_SELECTOR, {})
        return
    if original_catalog == PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RATIONAL_PARALLEL_TRANSFER_SELECTOR, {})
        return
    if original_catalog == PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_SELECTOR, {})
        return
    if original_catalog == PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PIECEWISE_DERIVATIVE_ALGEBRA_SELECTOR, {})
        return
    if original_catalog == PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PIECEWISE_ORDINARY_DERIVATIVE_SELECTOR, {})
        return
    if original_catalog == PRE_C111_LAYOUT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_C111_LAYOUT_SELECTOR, {})
        return
    if original_catalog == PRE_FINITE_HISTORICAL_ACTOR_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FINITE_HISTORICAL_ACTOR_SELECTOR, {})
        return
    if original_catalog == PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SERIES_HISTORICAL_UNIT_REPAIR_SELECTOR, {})
        return
    if original_catalog == PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_SELECTOR, {})
        return
    if original_catalog == PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RETAINED_POLYNOMIAL_TANGENTS_SELECTOR, {})
        return
    if original_catalog == PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_SELECTOR, {})
        return
    if original_catalog == PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTER_FUNCTION_READER_GUIDE_SELECTOR, {})
        return
    if original_catalog == PRE_PYTHON_ARRAY_RANK_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PYTHON_ARRAY_RANK_SELECTOR, {})
        return
    if original_catalog == PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_SELECTOR, {})
        return
    if original_catalog == PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ELECTRONICS_QUANTITY_UNITS_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_SAMPLE_LAYOUT_SELECTOR, {})
        return
    if original_catalog == PRE_SCALE5000_PREVIEW_HANDLE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SCALE5000_PREVIEW_HANDLE_SELECTOR, {})
        return
    if original_catalog == PRE_PYTHON_MASKED_COORDINATES_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PYTHON_MASKED_COORDINATES_SELECTOR, {})
        return
    if original_catalog == PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PHYSICAL_FUNCTION_GRAPHS_SELECTOR, {})
        return
    if original_catalog == PRE_POINTWISE_EVALUATION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_POINTWISE_EVALUATION_SELECTOR, {})
        return
    if original_catalog == PRE_QUANTITY_SAMPLING_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_QUANTITY_SAMPLING_SELECTOR, {})
        return
    if original_catalog == PRE_MIXED_POINTWISE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MIXED_POINTWISE_SELECTOR, {})
        return
    if original_catalog == PRE_MATH_WORKSPACE_DECLARATION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MATH_WORKSPACE_DECLARATION_SELECTOR, {})
        return
    if original_catalog == PRE_ACCEPTED_FIT_FUNCTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ACCEPTED_FIT_FUNCTION_SELECTOR, {})
        return
    if original_catalog == PRE_SPATIAL_ROLES_SI_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SPATIAL_ROLES_SI_SELECTOR, {})
        return
    if original_catalog == PRE_CSV_HEADER_VARIABLE_NAMES_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CSV_HEADER_VARIABLE_NAMES_SELECTOR, {})
        return
    if original_catalog == PRE_CURVE_SOURCE_ROLE_PROJECTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CURVE_SOURCE_ROLE_PROJECTION_SELECTOR, {})
        return
    if original_catalog == PRE_DATASET_NAMESPACE_DRAG_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_DATASET_NAMESPACE_DRAG_SELECTOR, {})
        return
    if original_catalog == PRE_HMS_CSV_OWNER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_HMS_CSV_OWNER_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSHEET_TABLE_SELECTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSHEET_TABLE_SELECTION_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_DEPENDENCY_SCAN_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_DEPENDENCY_SCAN_SELECTOR, {})
        return
    if original_catalog == PRE_NATIVE3D_SCALAR_FONT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NATIVE3D_SCALAR_FONT_SELECTOR, {})
        return
    if original_catalog == PRE_NATIVE3D_AXIS_UNICODE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NATIVE3D_AXIS_UNICODE_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_SCHEMA_REFERENCES_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_SCHEMA_REFERENCES_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_STEP_VIEWS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_STEP_VIEWS_SELECTOR, {})
        return
    if original_catalog == PRE_ALGEBRA_MANAGED_NOTEBOOK_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ALGEBRA_MANAGED_NOTEBOOK_SELECTOR, {})
        return
    if original_catalog == PRE_MATH_COMMAND_MAP_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_MATH_COMMAND_MAP_SELECTOR, {})
        return
    if original_catalog == PRE_DATASET_XYZ_PREVIEW_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_DATASET_XYZ_PREVIEW_SELECTOR, {})
        return
    if original_catalog == PRE_PLOT_V3_FIRST_SCENE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PLOT_V3_FIRST_SCENE_SELECTOR, {})
        return
    if original_catalog == PRE_WELCH_VARIANT_GRAPHICS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WELCH_VARIANT_GRAPHICS_SELECTOR, {})
        return
    if original_catalog == PRE_REGION_RASTER_DPI_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_REGION_RASTER_DPI_SELECTOR, {})
        return
    if original_catalog == PRE_FITTER_CLOSE_SAVE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FITTER_CLOSE_SAVE_SELECTOR, {})
        return
    if original_catalog == PRE_PLOT_AXIS_GLYPH_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PLOT_AXIS_GLYPH_SELECTOR, {})
        return
    if original_catalog == PRE_CANONICAL_GRID_VARIANT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CANONICAL_GRID_VARIANT_SELECTOR, {})
        return
    if original_catalog == PRE_PORTABLE_GRAPH_EXPORT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PORTABLE_GRAPH_EXPORT_SELECTOR, {})
        return
    if original_catalog == PRE_PLOTS_BASE_CONTEXT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PLOTS_BASE_CONTEXT_SELECTOR, {})
        return
    if original_catalog == PRE_GENERIC_CSV_HEADERLESS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_GENERIC_CSV_HEADERLESS_SELECTOR, {})
        return
    if original_catalog == PRE_WORKBENCH_SAVED_VIEW_LAYERS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKBENCH_SAVED_VIEW_LAYERS_SELECTOR, {})
        return
    if original_catalog == PRE_NATIVE3D_FIELD_ADMISSION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NATIVE3D_FIELD_ADMISSION_SELECTOR, {})
        return
    if original_catalog == PRE_STUDIO_DATASET_BINDINGS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_STUDIO_DATASET_BINDINGS_SELECTOR, {})
        return
    if original_catalog == PRE_CIRCUIT_SWEEP_IDENTITIES_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CIRCUIT_SWEEP_IDENTITIES_SELECTOR, {})
        return
    if original_catalog == PRE_SECTION_PROFILE_REFRESH_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SECTION_PROFILE_REFRESH_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSHEET_DRAFT_RECOVERY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSHEET_DRAFT_RECOVERY_SELECTOR, {})
        return
    if original_catalog == PRE_IMAGE_NAMED_HISTORY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_IMAGE_NAMED_HISTORY_SELECTOR, {})
        return
    if original_catalog == PRE_REGISTERED_FIT_WRITER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_REGISTERED_FIT_WRITER_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSPACE_PROVIDER_OPEN_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSPACE_PROVIDER_OPEN_SELECTOR, {})
        return
    if original_catalog == PRE_RATIONAL_POLE_SHAPE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RATIONAL_POLE_SHAPE_SELECTOR, {})
        return
    if original_catalog == PRE_GRAPH_RERENDER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_GRAPH_RERENDER_SELECTOR, {})
        return
    if original_catalog == PRE_XAS_PUBLICATION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_XAS_PUBLICATION_SELECTOR, {})
        return
    if original_catalog == PRE_IR_RUNTIME_BINDINGS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_IR_RUNTIME_BINDINGS_SELECTOR, {})
        return
    if original_catalog == PRE_SPICE_OPTIONAL_DATASET_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SPICE_OPTIONAL_DATASET_SELECTOR, {})
        return
    if original_catalog == PRE_FFT_TEMPORAL_CONFIGURATION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FFT_TEMPORAL_CONFIGURATION_SELECTOR, {})
        return
    if original_catalog == PRE_IR_WORKSPACE_FOCUS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_IR_WORKSPACE_FOCUS_SELECTOR, {})
        return
    if original_catalog == PRE_VIEWER_MANAGER_TITLE_WIDTH_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_VIEWER_MANAGER_TITLE_WIDTH_SELECTOR, {})
        return
    if original_catalog == PRE_SPICE_SESSION_INPUTS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_SPICE_SESSION_INPUTS_SELECTOR, {})
        return
    if original_catalog == PRE_REPEATABLE_ROW_LIMITS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_REPEATABLE_ROW_LIMITS_SELECTOR, {})
        return
    if original_catalog == PRE_GROUPED_ROW_SELECTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_GROUPED_ROW_SELECTION_SELECTOR, {})
        return
    if original_catalog == PRE_JOIN_RUN_PUBLICATION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_JOIN_RUN_PUBLICATION_SELECTOR, {})
        return
    if original_catalog == PRE_F1_SOURCE_CLOSURE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_F1_SOURCE_CLOSURE_SELECTOR, {})
        return
    if original_catalog == PRE_QUADRATIC_VIEWER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_QUADRATIC_VIEWER_SELECTOR, {})
        return
    if original_catalog == PRE_FORMAL_VARIATIONAL_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FORMAL_VARIATIONAL_SELECTOR, {})
        return
    if original_catalog == PRE_UML_DRAFT_STATUS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_UML_DRAFT_STATUS_SELECTOR, {})
        return
    if original_catalog == PRE_COMPACT_FUNCTION_HEADER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_COMPACT_FUNCTION_HEADER_SELECTOR, {})
        return
    if original_catalog == PRE_DECLARED_LEGENDRE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_DECLARED_LEGENDRE_SELECTOR, {})
        return
    if original_catalog == PRE_HISTORICAL_INSPECTION_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_HISTORICAL_INSPECTION_SELECTOR, {})
        return
    if original_catalog == PRE_LAPLACE_PULSE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_LAPLACE_PULSE_SELECTOR, {})
        return
    if original_catalog == PRE_NATIVE_LEGEND_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NATIVE_LEGEND_SELECTOR, {})
        return
    if original_catalog == PRE_FOURIER_PROVIDER_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FOURIER_PROVIDER_SELECTOR, {})
        return
    if original_catalog == PRE_FORMULA_SNIPPET_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FORMULA_SNIPPET_SELECTOR, {})
        return
    if original_catalog == PRE_ARTICLE_INSERT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ARTICLE_INSERT_SELECTOR, {})
        return
    if original_catalog == PRE_LAPLACE_PUBLIC_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_LAPLACE_PUBLIC_SELECTOR, {})
        return
    if original_catalog == PRE_JOB05_VIEWER_UNIT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_JOB05_VIEWER_UNIT_SELECTOR, {})
        return
    if original_catalog == PRE_FOURIER_GRID_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_FOURIER_GRID_SELECTOR, {})
        return
    if original_catalog == PRE_CRYSTAL_SOURCE_BINDING_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_CRYSTAL_SOURCE_BINDING_SELECTOR, {})
        return
    if original_catalog == PRE_WARM_GRAPH_DISCOVERY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WARM_GRAPH_DISCOVERY_SELECTOR, {})
        return
    if original_catalog == PRE_TRIG_ANGLE_UNITS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_TRIG_ANGLE_UNITS_SELECTOR, {})
        return
    if original_catalog == PRE_NATIVE3D_FIRST_STORE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_NATIVE3D_FIRST_STORE_SELECTOR, {})
        return
    if original_catalog == PRE_PLOT_FAILURE_RECEIPT_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PLOT_FAILURE_RECEIPT_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSHEET_118_124_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSHEET_118_124_SELECTOR, {})
        return
    if original_catalog == PRE_RUNTIME_CONTRACTS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_RUNTIME_CONTRACTS_SELECTOR, {})
        return
    if original_catalog == PRE_LIBRARY_STRUCTURE_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_LIBRARY_STRUCTURE_SELECTOR, {})
        return
    if original_catalog == PRE_PROTECTED_HISTORY_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_PROTECTED_HISTORY_SELECTOR, {})
        return
    if original_catalog == PRE_WORKSHEET_EM_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_WORKSHEET_EM_SELECTOR, {})
        return
    if original_catalog == PRE_ANALYSIS_VIEWERS_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_ANALYSIS_VIEWERS_SELECTOR, {})
        return
    if original_catalog == PRE_090_CATALOG:
        _check_same_inventory_closure(prior, active, read_framework, PRE_090_SELECTOR, VIEWER_090_095_TRANSITIONS)
        return
    if original_catalog in (POLYNOMIAL_AUTHORITY_CATALOG, KOREN_SPLIT_INSPECTOR_CATALOG):
        if original_catalog == KOREN_SPLIT_INSPECTOR_CATALOG and not host:
            fail('The split Koren transition is available only for its original Host')
        _check_recent_closure(prior, active, read_framework, original_catalog)
        return
    additions = KOREN_INSPECTION_ADDITIONS if SHARED_AST_INSPECTOR in prior else {}
    if prior.keys() & additions.keys() or (prior.keys() | additions.keys()) != active.keys():
        fail('The historical installed file inventory changed membership')
    for path, (size, sha256) in additions.items():
        if active[path] != dict(path=path, size=size, sha256=sha256):
            fail('The installed Koren inspection source differs from its exact reviewed addition')
        read_framework(path, size, sha256)
    transitions = dict(SESSION_PERFORMANCE_TRANSITIONS)
    if original_catalog in (C136_CATALOG, C141_CATALOG, C142_CATALOG, C143_CATALOG, C144_CATALOG, C145_CATALOG, C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG) or original_catalog in SESSION_INSPECTION_RELEASES:
        previous_reader = SESSION_INSPECTION_RELEASES.get(original_catalog, SESSION_PERFORMANCE_TRANSITIONS[SESSION_INSPECTION][1])
        transitions = {
            path: (previous_reader if path == SESSION_INSPECTION else installed, installed)
            for path, (_, installed) in transitions.items()
        }
    if original_catalog in (C136_CATALOG, C141_CATALOG, C142_CATALOG, C143_CATALOG, C144_CATALOG, C145_CATALOG, C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
        transitions.update({path: (installed, installed)
                            for path, (_, installed) in RESOURCE_CLI_TRANSITIONS.items()})
    else:
        transitions.update(RESOURCE_CLI_TRANSITIONS)
    if original_catalog in (C142_CATALOG, C143_CATALOG, C144_CATALOG, C145_CATALOG, C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
        transitions.update({path: (installed, installed)
                            for path, (_, installed) in REGISTERED_JOB_SNAPSHOT_TRANSITIONS.items()})
    else:
        transitions.update(REGISTERED_JOB_SNAPSHOT_TRANSITIONS)
    if original_catalog in (C143_CATALOG, C144_CATALOG, C145_CATALOG, C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
        transitions.update({path: (installed, installed)
                            for path, (_, installed) in SCOPED_PUBLICATION_TRANSITIONS.items()})
    else:
        transitions.update(SCOPED_PUBLICATION_TRANSITIONS)
    # Check the exact intermediate source while retaining each release's preimage.
    for package, already_installed in ((TARGETED_DATASET_TRANSITIONS, original_catalog in (C144_CATALOG, C145_CATALOG, C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG)),
                                       (PRODUCER_REGISTRY_TRANSITIONS, original_catalog in (C145_CATALOG, C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG)),
                                       (PRIVATE_REGISTRY_TRANSITIONS, original_catalog in (C146_CATALOG, C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG))):
        for path, (previous, installed) in package.items():
            original, reviewed_preimage = transitions.get(path, (previous, previous))
            if reviewed_preimage != previous:
                fail('A Dataset transition is missing its exact intermediate source')
            transitions[path] = (installed if already_installed else original, installed)
    for path, (previous, installed) in OCTAVE_DEBUGGER_TRANSITIONS.items():
        if path in prior:
            transitions[path] = (installed if original_catalog in (C147_CATALOG, C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG) else previous, installed)
    if original_catalog == C116_CATALOG:
        previous_policy = C116_PLOT_NATIVE3D_POLICY
    elif original_catalog in (X_LEVEL_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG):
        previous_policy = PRE_X_LEVEL_PLOT_NATIVE3D_POLICY
    elif original_catalog in (PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
        previous_policy = PRE_LEGEND_PLOT_NATIVE3D_POLICY
    elif original_catalog == NATIVE_LEGEND_CATALOG:
        previous_policy = CURRENT_PLOT_NATIVE3D_POLICY
    else:
        previous_policy = PRE_LEVEL_SCALE_PLOT_NATIVE3D_POLICY
    transitions[PLOT_NATIVE3D_POLICY] = (previous_policy, CURRENT_PLOT_NATIVE3D_POLICY)
    planar_before, planar_installed = PLANAR_WORKFLOW_TRANSITION
    if original_catalog in (LEGEND_PARENT_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
        planar_before = planar_installed
    transitions[PLANAR_WORKFLOW_POLICY] = (planar_before, planar_installed)
    transitions.update({path: (installed if original_catalog == NATIVE_LEGEND_CATALOG else previous, installed)
                        for path, (previous, installed) in LEGEND_PRESENTATION_TRANSITIONS.items()})
    if PIECEWISE_EVALUATOR in prior:
        previous_evaluator = (PRIOR_PIECEWISE_EVALUATOR if original_catalog in (C116_CATALOG, C123_CATALOG)
                              else CURRENT_PIECEWISE_EVALUATOR)
        transitions[PIECEWISE_EVALUATOR] = (previous_evaluator, CURRENT_PIECEWISE_EVALUATOR)
    for path, (previous, installed) in INDEXED_REGISTRY_TRANSITIONS.items():
        if path not in prior:
            continue
        original, reviewed_preimage = transitions.get(path, (previous, previous))
        if reviewed_preimage != previous:
            fail('An indexed source transition differs from the exact C146 preimage')
        transitions[path] = (installed if original_catalog in (C148_CATALOG, C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG) else original), installed
    transitions.update({path: (installed if original_catalog in (C159_CATALOG, MARKDOWN_RETAINED_CATALOG, E01_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG) else previous, installed)
                        for path, (previous, installed) in MARKDOWN_WORKSPACE_TRANSITIONS.items()})
    transitions.update({path: (installed if original_catalog in (MARKDOWN_RETAINED_CATALOG, X_LEVEL_PARENT_CATALOG, APPLICATION_PACKET_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, PREVIOUS_APPLICATION_CATALOG, NATIVE_LEGEND_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG) else previous, installed)
                        for path, (previous, installed) in MARKDOWN_EDITOR_TRANSITIONS.items()})
    for path, (older, choice, packet, installed) in SCRIPT_CHOICE_TRANSITIONS.items():
        original, intermediate = transitions.get(path, (older, older))
        if intermediate != older:
            fail('The Script Library dependency differs from its reviewed predecessor')
        if original_catalog in (X_LEVEL_PARENT_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, NATIVE_LEGEND_CATALOG):
            original = choice
        elif original_catalog == APPLICATION_PACKET_CATALOG:
            original = packet
        elif original_catalog in (PREVIOUS_APPLICATION_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
            original = installed
        transitions[path] = (original, installed)
    for path, (installed, known_preimages) in PACKET_TRANSITIONS.items():
        if path not in prior:
            continue
        row = prior[path]
        before = (row['size'], row['sha256'])
        curve_pin, packet_pin = PACKET_ORIGIN_PINS[path]
        if original_catalog in (X_LEVEL_PARENT_CATALOG, PLANAR_PARENT_CATALOG, LEGEND_PARENT_CATALOG, NATIVE_LEGEND_CATALOG):
            expected = curve_pin
        elif original_catalog == APPLICATION_PACKET_CATALOG:
            expected = packet_pin
        elif original_catalog in (PREVIOUS_APPLICATION_CATALOG, APPLICATION_BEFORE_LEGEND_CATALOG):
            expected = installed
        else:
            expected = transitions.get(path, (before, before))[0]
        if path in READ_CAPACITY_TRANSITIONS:
            intermediate, current = READ_CAPACITY_TRANSITIONS[path]
            if intermediate != installed:
                fail('The read-capacity transition has a different reviewed intermediate source')
            if shared_inspector_origin:
                expected = current
                known_preimages = (current,)
            installed = current
        if before not in known_preimages or before != expected:
            fail('The archived source differs from its exact packet transition')
        transitions[path] = (before, installed)
    if shared_inspector_origin:
        transitions = {path: (installed, installed) for path, (_, installed) in transitions.items()}
    for path, (intermediate, installed) in KOREN_INSPECTION_TRANSITIONS.items():
        if path not in prior:
            continue
        if path in transitions:
            previous, reviewed_intermediate = transitions[path]
            if reviewed_intermediate != intermediate:
                fail('The Koren inspection transition differs from its reviewed predecessor')
        else:
            if PIECEWISE_HOST_PINS.get(path) != intermediate[1]:
                fail('The Koren inspection policy lacks its reviewed predecessor')
            row = prior[path]
            previous = (row['size'], row['sha256'])
            if shared_inspector_origin and previous != intermediate:
                fail('The archived Koren inspection policy differs from its reviewed origin')
        transitions[path] = (previous, installed)
    if PREFIX_ACTOR_SOURCE in prior:
        row = prior[PREFIX_ACTOR_SOURCE]
        previous = (row['size'], row['sha256'])
        if shared_inspector_origin and previous != PREFIX_ACTOR_TRANSITION[0]:
            fail('The archived prefix actor differs from its reviewed origin')
        transitions[PREFIX_ACTOR_SOURCE] = (previous, PREFIX_ACTOR_TRANSITION[1])
    for path, (intermediate, installed) in VIEWER_HISTORY_TRANSITIONS.items():
        if path not in prior:
            continue
        previous, previous_target = transitions.get(path, (intermediate, intermediate))
        if previous_target != intermediate:
            fail('The Viewer or History source differs from its reviewed predecessor')
        transitions[path] = previous, installed
    for path, (previous, installed) in transitions.items():
        installed = _advance_viewer_source(path, installed)
        if (prior.get(path) != dict(path=path, size=previous[0], sha256=previous[1])
                or active.get(path) != dict(path=path, size=installed[0], sha256=installed[1])):
            fail('An installed source differs from its exact reviewed historical transition')
        read_framework(path, *installed)
    for path in prior:
        if prior[path] == active[path] or path in transitions:
            continue
        if (path not in _C116_HOST_TRANSITION
                or path not in _C116_RESEALED and active[path]['sha256'] != PIECEWISE_HOST_PINS[path]):
            fail('An installed source changed outside the qualified historical transition')


def _select_release(captured, provider, reference, catalog, current_manifest, current_profile,
                    current_backend, read_framework):
    original_catalog = reference['catalog_sha256']
    if RELEASE_MANIFESTS.get(original_catalog, {}).get(provider) != reference['manifest_sha256']:
        fail('The Function requires its exact original release catalog')
    historical, original = captured['catalog'], captured['provider']
    profile = deepcopy(captured['profile'])
    backend = dict(path=f'plugins/models/{provider}/backend.json', sha256=reference['backend_sha256'])
    profile_row = dict(provider_id=provider, path=f'plugins/models/{provider}/profile.json',
                       sha256=reference['profile_sha256'])
    polynomial = provider == 'polynomial.scaled_binary64_v1'
    collection = 'retained_profiles' if polynomial else 'function_profiles'
    if provider == PHYSICAL_PROVIDER:
        collection = 'physical_surface_profiles'
    if provider == KOREN_PROVIDER:
        collection = 'koren_static_profiles'
    if provider == FOURIER_PROVIDER:
        collection = 'fourier_profiles'
    if provider == PULSE_PROVIDER:
        collection = 'laplace_pulse_profiles'
    profiles = historical[collection]
    if (profile['backend_manifest'] != backend
            or [row for row in profiles if row['provider_id'] == provider] != [profile_row]):
        fail('The historical Function lacks its original registered profile and Host')
    if provider == 'function.quantity_real_ast_v1' and original_catalog in (PRE_MIXED_POINTWISE_CATALOG,PRE_QUANTITY_SAMPLING_CATALOG):
        path = 'core/mathematics/quantity_expression_samples_v1.py'
        expected = dict(path=path,size=8783,sha256='a3e3c775932cde4c3f7d033cd92678f7bc225b82d4cbd630f42653c93862804a')
        matches = [row for row in current_backend['framework_files'] if row['path'] == path]
        if matches != [expected]:
            fail('The quantity Host must bind the exact new expression compiler')
        read_framework(path, expected['size'], expected['sha256'])
        current_backend = dict(current_backend, framework_files=[
            row for row in current_backend['framework_files'] if row['path'] != path])
    if (provider == 'function.quantity_pointwise_sum_v1'
            and original_catalog in (PRE_QUANTITY_SAMPLING_CATALOG, PRE_POINTWISE_EVALUATION_CATALOG)):
        path = 'core/python/gxtxt_pointwise_evaluation_v1.py'
        expected = dict(path=path, size=9683, sha256='c627a93e253999c584243a118a7faf3a6ee65d951bfc2ce4a6a70f1da0a369e8')
        before, after = PHYSICAL_FUNCTION_GRAPHS_TRANSITIONS[path]
        if (expected['size'], expected['sha256']) != before:
            fail('The pointwise expression adapter lacks its reviewed predecessor')
        prior, installed = ELECTRONICS_QUANTITY_UNITS_TRANSITIONS[path]
        if after != prior:
            fail('The pointwise expression adapter lacks its reviewed electrical predecessor')
        expected = dict(path=path, size=installed[0], sha256=installed[1])
        rows = current_backend['framework_files']
        if [row for row in rows if row['path'] == path] != [expected]:
            fail('The pointwise Host must bind the exact installed expression adapter')
        read_framework(path, expected['size'], expected['sha256'])
        current_backend = dict(current_backend, framework_files=[row for row in rows if row['path'] != path])
    check_release_closure(captured['backend'], current_backend, original_catalog, read_framework, host=True)
    if provider == KOREN_PROVIDER:
        actor_path = f'plugins/models/{provider}/octave_actor.json'
        old_actor, = (row for row in captured['backend']['framework_files'] if row['path'] == actor_path)
        active_actor, = (row for row in current_backend['framework_files'] if row['path'] == actor_path)
        if old_actor != active_actor:
            fail('The archived Koren actor differs from the installed actor')
        archived = f"plugins/models/{provider}/read_contracts/{reference['manifest_sha256']}/octave_actor.json"
        read_framework(archived, old_actor['size'], old_actor['sha256'])
        read_framework(actor_path, active_actor['size'], active_actor['sha256'])
    manifest = deepcopy(original)
    dependency = manifest['pinned_dependencies'][0]['reference']
    current_ref = current_profile['backend_manifest']
    if dependency['content_sha256'] != backend['sha256'] or current_ref['path'] != backend['path']:
        fail('The historical Function does not bind its original backend')
    dependency['content_sha256'] = current_ref['sha256']
    profile['backend_manifest'] = current_ref
    if polynomial:
        profile['owner']['implementation_source']['content_sha256'] = current_ref['sha256']
        profile['dependencies'][0]['source']['content_sha256'] = current_ref['sha256']
        current_numeric_origin = original_catalog in (PRE_MIXED_POINTWISE_CATALOG, PRE_QUANTITY_SAMPLING_CATALOG, PRE_POINTWISE_EVALUATION_CATALOG, PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG, PRE_PYTHON_MASKED_COORDINATES_CATALOG, PRE_SCALE5000_PREVIEW_HANDLE_CATALOG, PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG, PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG, PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG, PRE_PYTHON_ARRAY_RANK_CATALOG, PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG, PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG, PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG, PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG, PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG, PRE_FINITE_HISTORICAL_ACTOR_CATALOG, PRE_C111_LAYOUT_CATALOG, PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG, PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG)
        _rebind_polynomial_numeric_authority(
            manifest, profile, captured['backend'], current_backend, read_framework, current_origin=current_numeric_origin, parent_origin=original_catalog in (PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG),
            installed_origin=original_catalog in (POLYNOMIAL_AUTHORITY_CATALOG, PRE_090_CATALOG, PRE_ANALYSIS_VIEWERS_CATALOG, PRE_WORKSHEET_EM_CATALOG, PRE_PROTECTED_HISTORY_CATALOG, PRE_LIBRARY_STRUCTURE_CATALOG, PRE_RUNTIME_CONTRACTS_CATALOG, PRE_WORKSHEET_118_124_CATALOG, PRE_PLOT_FAILURE_RECEIPT_CATALOG, PRE_NATIVE3D_FIRST_STORE_CATALOG, PRE_TRIG_ANGLE_UNITS_CATALOG, PRE_WARM_GRAPH_DISCOVERY_CATALOG, PRE_CRYSTAL_SOURCE_BINDING_CATALOG, PRE_FOURIER_GRID_CATALOG, PRE_JOB05_VIEWER_UNIT_CATALOG, PRE_LAPLACE_PUBLIC_CATALOG, PRE_ARTICLE_INSERT_CATALOG, PRE_FORMULA_SNIPPET_CATALOG, PRE_FOURIER_PROVIDER_CATALOG, PRE_NATIVE_LEGEND_CATALOG, PRE_LAPLACE_PULSE_CATALOG, PRE_HISTORICAL_INSPECTION_CATALOG, PRE_DECLARED_LEGENDRE_CATALOG, PRE_COMPACT_FUNCTION_HEADER_CATALOG, PRE_UML_DRAFT_STATUS_CATALOG, PRE_FORMAL_VARIATIONAL_CATALOG, PRE_QUADRATIC_VIEWER_CATALOG, PRE_F1_SOURCE_CLOSURE_CATALOG, PRE_JOIN_RUN_PUBLICATION_CATALOG, PRE_GROUPED_ROW_SELECTION_CATALOG, PRE_REPEATABLE_ROW_LIMITS_CATALOG, PRE_SPICE_SESSION_INPUTS_CATALOG, PRE_VIEWER_MANAGER_TITLE_WIDTH_CATALOG, PRE_IR_WORKSPACE_FOCUS_CATALOG, PRE_FFT_TEMPORAL_CONFIGURATION_CATALOG, PRE_SPICE_OPTIONAL_DATASET_CATALOG, PRE_IR_RUNTIME_BINDINGS_CATALOG, PRE_XAS_PUBLICATION_CATALOG, PRE_GRAPH_RERENDER_CATALOG, PRE_RATIONAL_POLE_SHAPE_CATALOG, PRE_WORKSPACE_PROVIDER_OPEN_CATALOG, PRE_REGISTERED_FIT_WRITER_CATALOG, PRE_IMAGE_NAMED_HISTORY_CATALOG, PRE_WORKSHEET_DRAFT_RECOVERY_CATALOG, PRE_SECTION_PROFILE_REFRESH_CATALOG, PRE_CIRCUIT_SWEEP_IDENTITIES_CATALOG, PRE_STUDIO_DATASET_BINDINGS_CATALOG, PRE_NATIVE3D_FIELD_ADMISSION_CATALOG, PRE_WORKBENCH_SAVED_VIEW_LAYERS_CATALOG, PRE_GENERIC_CSV_HEADERLESS_CATALOG, PRE_PLOTS_BASE_CONTEXT_CATALOG, PRE_PORTABLE_GRAPH_EXPORT_CATALOG, PRE_CANONICAL_GRID_VARIANT_CATALOG, PRE_PLOT_AXIS_GLYPH_CATALOG, PRE_FITTER_CLOSE_SAVE_CATALOG, PRE_REGION_RASTER_DPI_CATALOG, PRE_WELCH_VARIANT_GRAPHICS_CATALOG, PRE_PLOT_V3_FIRST_SCENE_CATALOG, PRE_DATASET_XYZ_PREVIEW_CATALOG, PRE_MATH_COMMAND_MAP_CATALOG, PRE_ALGEBRA_MANAGED_NOTEBOOK_CATALOG, PRE_ALGEBRA_STEP_VIEWS_CATALOG, PRE_ALGEBRA_SCHEMA_REFERENCES_CATALOG, PRE_NATIVE3D_AXIS_UNICODE_CATALOG, PRE_NATIVE3D_SCALAR_FONT_CATALOG, PRE_ALGEBRA_DEPENDENCY_SCAN_CATALOG, PRE_WORKSHEET_TABLE_SELECTION_CATALOG, PRE_HMS_CSV_OWNER_CATALOG, PRE_DATASET_NAMESPACE_DRAG_CATALOG, PRE_CURVE_SOURCE_ROLE_PROJECTION_CATALOG, PRE_CSV_HEADER_VARIABLE_NAMES_CATALOG, PRE_SPATIAL_ROLES_SI_CATALOG, PRE_ACCEPTED_FIT_FUNCTION_CATALOG, PRE_MATH_WORKSPACE_DECLARATION_CATALOG, PRE_MIXED_POINTWISE_CATALOG, PRE_QUANTITY_SAMPLING_CATALOG, PRE_POINTWISE_EVALUATION_CATALOG, PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG, PRE_PYTHON_MASKED_COORDINATES_CATALOG, PRE_SCALE5000_PREVIEW_HANDLE_CATALOG, PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG, PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG, PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG, PRE_PYTHON_ARRAY_RANK_CATALOG, PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG, PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG, PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG, PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG, PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG, PRE_FINITE_HISTORICAL_ACTOR_CATALOG, PRE_C111_LAYOUT_CATALOG, PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG, PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_MATH_DOC_ALIAS169_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG))
    exact_physical_transition = None
    if (provider == 'function.quantity_real_ast_v1'
            and original_catalog in (PRE_POINTWISE_EVALUATION_CATALOG, PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG,
                                         PRE_PYTHON_MASKED_COORDINATES_CATALOG, PRE_SCALE5000_PREVIEW_HANDLE_CATALOG, PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG, PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG, PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG, PRE_PYTHON_ARRAY_RANK_CATALOG, PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG, PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG, PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG, PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG, PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG, PRE_FINITE_HISTORICAL_ACTOR_CATALOG, PRE_C111_LAYOUT_CATALOG, PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG, PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG)):
        exact_physical_transition = 'quantity_execution_profiles'
    if (provider == 'function.quantity_pointwise_sum_v1'
            and original_catalog in (PRE_PHYSICAL_FUNCTION_GRAPHS_CATALOG, PRE_PYTHON_MASKED_COORDINATES_CATALOG,
                                     PRE_SCALE5000_PREVIEW_HANDLE_CATALOG, PRE_ALGEBRA_SAMPLE_LAYOUT_CATALOG, PRE_ELECTRONICS_QUANTITY_UNITS_CATALOG, PRE_FITTER_NONPOLYNOMIAL_FEEDBACK_CATALOG, PRE_PYTHON_ARRAY_RANK_CATALOG, PRE_FITTER_FUNCTION_READER_GUIDE_CATALOG, PRE_RETAINED_POLYNOMIAL_SAMPLED_SLOPES_CATALOG, PRE_RETAINED_POLYNOMIAL_TANGENTS_CATALOG, PRE_PIECEWISE_HISTORICAL_UNIT_EVALUATION_CATALOG, PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG, PRE_FINITE_HISTORICAL_ACTOR_CATALOG, PRE_C111_LAYOUT_CATALOG, PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG, PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG)):
        exact_physical_transition = 'pointwise_execution_profiles'
    if provider in RELEASE_ACTOR_PROFILES or exact_physical_transition:
        collection = exact_physical_transition or RELEASE_ACTOR_PROFILES[provider]
        old_actor, = historical[collection]
        new_actor, = catalog[collection]
        old_ref, new_ref = (actor['backend_manifest'] for actor in (old_actor, new_actor))
        dependency = manifest['pinned_dependencies'][1]['reference']
        if (old_actor['provider_id'] != provider or new_actor['provider_id'] != provider
                or old_ref['path'] != new_ref['path'] or dependency['content_sha256'] != old_ref['sha256']):
            fail('The historical Function actor differs from the registered successor')
        archived_path = f"plugins/models/{provider}/read_contracts/{reference['manifest_sha256']}/{old_ref['path'].rsplit('/', 1)[1]}"
        captured['release_actor'] = dict(archived=dict(path=archived_path, sha256=old_ref['sha256']),
                                         current=new_ref, original_catalog=original_catalog)
        dependency['content_sha256'] = new_ref['sha256']
        if exact_physical_transition:
            prior_actor = json.loads(read_framework(archived_path, 1048576, old_ref['sha256']))
            active_actor = json.loads(read_framework(new_ref['path'], 1048576, new_ref['sha256']))
            check_release_closure(prior_actor, active_actor, original_catalog, read_framework)
    if (provider == 'function.quantity_real_ast_v1'
            and original_catalog in (PRE_MIXED_POINTWISE_CATALOG,PRE_QUANTITY_SAMPLING_CATALOG)):
        # The exact predecessor was notation-only. Strip only the newly
        # registered execution declaration for data-read comparison.
        active = deepcopy(current_manifest)
        operation = active['operations'].pop()
        actor, = catalog['quantity_execution_profiles']
        reference = actor['backend_manifest']
        dependency = active['pinned_dependencies'].pop()
        if (actor['provider_id'] != provider or reference['path'] !=
                'plugins/models/function.quantity_real_ast_v1/numeric-quantity-backend.json'
                or active.pop('required_apis') != [dict(dependency_id='dep.numeric',
                    api_id='NUMERIC_API_v1',minimum_api_version=1,
                    capabilities=['safe_mathematical_expressions'],required_for=['evaluate'])]
                or dependency != dict(reference=dict(kind='provider_model',id='NUMERIC_API_v1',
                    revision='installed.backend.v1',content_sha256=reference['sha256']),
                    provider_version='1.67.0',required_for=['evaluate'])
                or operation['operation_id'] != 'evaluate'
                or operation['result_schema_ref'] != 'urn:gxtxt:mathematics:quantity-expression-evaluation-wire:v1'
                or len(manifest['operations']) != 1 or len(manifest['pinned_dependencies']) != 1
                or manifest['required_apis']):
            fail('The historical quantity Function does not preserve its exact notation-only contract')
        active['required_apis'] = []
        current_manifest = active
    if (provider == 'function.quantity_pointwise_sum_v1'
            and original_catalog in (PRE_QUANTITY_SAMPLING_CATALOG, PRE_POINTWISE_EVALUATION_CATALOG)):
        # The exact predecessor was notation-only. Strip only the newly
        # registered execution declaration for data-read comparison.
        active = deepcopy(current_manifest)
        operation = active['operations'].pop()
        actor, = catalog['pointwise_execution_profiles']
        reference = actor['backend_manifest']
        dependency = active['pinned_dependencies'].pop()
        if (actor['provider_id'] != provider or reference['path'] !=
                'plugins/models/function.quantity_pointwise_sum_v1/numeric-pointwise-backend.json'
                or active.pop('required_apis') != [dict(dependency_id='dep.numeric',
                    api_id='NUMERIC_API_v1',minimum_api_version=1,
                    capabilities=['safe_mathematical_expressions'],required_for=['evaluate'])]
                or dependency != dict(reference=dict(kind='provider_model',id='NUMERIC_API_v1',
                    revision='installed.backend.v1',content_sha256=reference['sha256']),
                    provider_version='1.67.0',required_for=['evaluate'])
                or operation['operation_id'] != 'evaluate'
                or operation['result_schema_ref'] != 'urn:gxtxt:mathematics:pointwise-evaluation-wire:v1'
                or len(manifest['operations']) != 1 or len(manifest['pinned_dependencies']) != 1
                or manifest['required_apis']):
            fail('The historical pointwise Function does not preserve its exact notation-only contract')
        active['required_apis'] = []
        current_manifest = active
    if (provider == 'function.quantity_pointwise_sum_v1'
            and original_catalog in (PRE_QUANTITY_SAMPLING_CATALOG, PRE_POINTWISE_EVALUATION_CATALOG)):
        operation, = manifest['operations']
        authority = operation['authority']
        if (manifest['implementation_sha256'] != '151fe2fc33f0c304812974cf9e7e0674c61d2ce002b250ff2f0210894c24504f'
                or authority['implementation_sha256'] != '151fe2fc33f0c304812974cf9e7e0674c61d2ce002b250ff2f0210894c24504f'
                or profile['rule_source_sha256'] != '151fe2fc33f0c304812974cf9e7e0674c61d2ce002b250ff2f0210894c24504f'
                or current_manifest['implementation_sha256'] != '5420bc290ee5d5ad480bbae6dab45e5367725034d825c2808ff4e44b224b3f6c'
                or current_manifest['operations'][0]['authority']['implementation_sha256'] != '5420bc290ee5d5ad480bbae6dab45e5367725034d825c2808ff4e44b224b3f6c'
                or current_profile['rule_source_sha256'] != '5420bc290ee5d5ad480bbae6dab45e5367725034d825c2808ff4e44b224b3f6c'):
            fail('The historical mixed validator differs from its reviewed implementation transition')
        manifest['implementation_sha256'] = authority['implementation_sha256'] = '5420bc290ee5d5ad480bbae6dab45e5367725034d825c2808ff4e44b224b3f6c'
        profile['rule_source_sha256'] = '5420bc290ee5d5ad480bbae6dab45e5367725034d825c2808ff4e44b224b3f6c'
        captured['pointwise_rule_transition'] = dict(previous_sha256='151fe2fc33f0c304812974cf9e7e0674c61d2ce002b250ff2f0210894c24504f',
                                                   current_sha256='5420bc290ee5d5ad480bbae6dab45e5367725034d825c2808ff4e44b224b3f6c')
    if provider == 'function.quantity_real_ast_v1' and profile['rule_source_sha256'] != current_profile['rule_source_sha256']:
        previous = profile['rule_source_sha256']
        active = 'b76a641a30c9fd49874ed5f4333c31e891faec764287381bb430691ee2755a38'
        new_policy = 'gxtxt.unit-policy.quantity-real-ast.homogeneous-electrical.v2'
        policies = {
            'bc0718e93401bf797508617c7c9150f62c256c4d7def823238bb73a400c47d90': 'gxtxt.unit-policy.quantity-real-ast.coherent-cartesian.v1',
            'b8aa8241aef90e669ac1872ef1b68a12270e059100073d35659bf2b12fb6244c': new_policy,
        }
        if (previous not in policies or manifest['implementation_sha256'] != previous
                or current_profile['rule_source_sha256'] != active or current_manifest['implementation_sha256'] != active):
            fail('The quantity Function has no verified transition to the installed exponential rule.')
        constructors = [r for r in manifest['operations'] if r['operation_id'] == 'construct_function']
        current = [r for r in current_manifest['operations'] if r['operation_id'] == 'construct_function']
        if (len(constructors) != 1 or len(current) != 1 or constructors[0]['authority']['implementation_sha256'] != previous
                or current[0]['authority']['implementation_sha256'] != active):
            fail('The archived quantity declaration does not retain its exact original constructor.')
        old_policy = policies[previous]
        if (any(r['unit_domain_binding_policy_id'] != old_policy for r in manifest['operations'])
                or any(r['unit_domain_binding_policy_id'] != new_policy for r in current_manifest['operations'])):
            fail('The quantity Function has an unrecognized Unit proof policy.')
        for r in manifest['operations']:
            r['unit_domain_binding_policy_id'] = new_policy
        constructors[0]['authority']['implementation_sha256'] = active
        profile['rule_source_sha256'] = manifest['implementation_sha256'] = active
        captured['quantity_rule_transition'] = dict(previous_sha256=previous,current_sha256=active)
    if provider == PIECEWISE_PROVIDER and original_catalog in (PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG):
        # The immediate predecessor already registered ordinary differentiation. Preserve its
        # original declaration and use the exact installed polynomial actor for execution.
        polynomial = 'polynomial.scaled_binary64_v1'
        base = f'plugins/models/{polynomial}'
        original_profile, = historical['retained_profiles']
        active_profile, = catalog['retained_profiles']
        profile_path = base + '/profile.json'
        if any(row['provider_id'] != polynomial or row['path'] != profile_path
               for row in (original_profile, active_profile)):
            fail('The historical derivative requires its original polynomial runtime registration')
        original_manifest = RELEASE_MANIFESTS[original_catalog][polynomial]
        archive_dir = base + '/read_contracts/' + original_manifest
        stored_profile = json.loads(read_framework(archive_dir + '/profile.json', 65536, original_profile['sha256']))
        runtime_profile = json.loads(read_framework(profile_path, 65536, active_profile['sha256']))
        stored = stored_profile['backend_manifest']
        runtime = runtime_profile['backend_manifest']
        backend_path = base + '/backend.json'
        if any(ref['path'] != backend_path for ref in (stored, runtime)):
            fail('The historical derivative does not bind the exact original polynomial backend')
        dependency = manifest['pinned_dependencies'][-1]
        def expected(ref):
            return dict(reference=dict(kind='provider_model', id=polynomial, revision='installed.backend.v1',
                                       content_sha256=ref['sha256']), provider_version='1.0.0', required_for=['study'])
        if dependency != expected(stored) or current_manifest['pinned_dependencies'][-1] != expected(runtime):
            fail('The historical derivative dependency differs from its exact installed successor')
        archived_backend = json.loads(read_framework(archive_dir + '/backend.json', 1048576, stored['sha256']))
        active_backend = json.loads(read_framework(backend_path, 1048576, runtime['sha256']))
        check_release_closure(archived_backend, active_backend, original_catalog, read_framework, host=True)
        manifest['pinned_dependencies'][-1] = expected(runtime)
        captured['piecewise_derivative_runtime_transition'] = dict(previous_sha256=stored['sha256'],
                                                                 current_sha256=runtime['sha256'])
    extrema_successor = None
    if (provider == PIECEWISE_PROVIDER
            and current_manifest['implementation_sha256'] == '3b33caeb7d7a3767dab8f8a405ef4665851abe0e3c28e633c26649c8958cf63a'
            and original['implementation_sha256'] != current_manifest['implementation_sha256']):
        extrema_successor = current_manifest['implementation_sha256']
        previous_constructor = 'ac48e76dc0778a0c3009ad4158024633567a6c3ff93dc47c8622777c2c2181f1'
        constructors = ('8a3472eb69627481ee44fc8635a52182c70c264838d010cca52247ee8da6c1b7',
                        'e6d08e0a63aa486424862615cf96f12d3a6dfc084ee11f8f11fbc0acd9c9c922', previous_constructor)
        if (original['implementation_sha256'] not in constructors
                or current_profile['rule_source_sha256'] != extrema_successor
                or current_manifest['operations'][0]['operation_id'] != 'construct_function'
                or current_manifest['operations'][0]['authority']['implementation_sha256'] != extrema_successor):
            fail('The stored piecewise Function has an unrecognized constructor transition')
        current_manifest = deepcopy(current_manifest)
        current_profile = deepcopy(current_profile)
        extrema = current_manifest['operations'].pop()
        declaration = json.dumps(extrema, sort_keys=True, separators=(',', ':'), ensure_ascii=False).encode('utf-8')
        if (extrema.get('operation_id') != 'bounded_piecewise_extrema'
                or hashlib.sha256(declaration).hexdigest() != '3bde6494342109941cd8e9f7f7a113975a8621596518f23f03363aebaebaf696'):
            fail('The current piecewise extrema declaration differs from its reviewed contract')
        current_profile['rule_source_sha256'] = previous_constructor
        current_manifest['implementation_sha256'] = previous_constructor
        current_manifest['operations'][0]['authority']['implementation_sha256'] = previous_constructor
    if provider == PIECEWISE_PROVIDER and original_catalog not in (PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG):
        # Compare the complete older value-only declaration against its exact scientific successor.
        # The archived Provider handed to the reader retains its original operation list.
        current_manifest = deepcopy(current_manifest)
        current_profile = deepcopy(current_profile)
        pre_derivative, with_derivative = 'e6d08e0a63aa486424862615cf96f12d3a6dfc084ee11f8f11fbc0acd9c9c922', 'ac48e76dc0778a0c3009ad4158024633567a6c3ff93dc47c8622777c2c2181f1'
        if (current_manifest['implementation_sha256'] != with_derivative
                or current_profile['rule_source_sha256'] != with_derivative
                or current_manifest['operations'][0]['authority']['implementation_sha256'] != with_derivative):
            fail('Unknown piecewise derivative constructor transition')
        extra = current_manifest['operations'].pop()
        if extra != {'operation_id': 'ordinary_first_derivative', 'operation_version': 1, 'label': 'Evaluate an ordinary first derivative', 'description': 'Evaluate a declared polynomial derivative at each coordinate with its actual source branch and scientific status.', 'input_kinds': ['expression_ast'], 'result_kinds': ['numeric_result'], 'arguments': [{'name': 'recipe', 'schema_ref': 'urn:gxtxt:mathematics:ast-function-recipe:v1', 'required': True, 'nullable': False, 'meaning': 'Typed declared AST source fields with actual original Unit references and registered full-node schema pins'}, {'name': 'queries', 'schema_ref': 'urn:gxtxt:mathematics:finite-polynomial-queries:v1', 'required': True, 'nullable': False, 'meaning': 'Ordered coordinates encoded as exact IEEE binary64 bits in the coordinate Unit.'}], 'result_schema_ref': 'urn:gxtxt:mathematics:piecewise-ordinary-first-derivative-wire:v1', 'classification_policy': 'fixed', 'possible_classifications': ['numerical'], 'unit_domain_binding_policy_id': 'gxtxt.unit-policy.piecewise.cartesian-dimensionless.v1', 'semantic_validator_ids': ['gxtxt.rule.scalar-piecewise.v1'], 'authority': {'owner_kind': 'module', 'owner_id': 'math.numeric', 'api_id': 'NUMERIC_API_v1', 'api_version': 1, 'operation_id': 'polynomial_evaluate', 'implementation_sha256': 'dba9ce38937e36c116f19f8519bcad7b8abc5cfaa2d1070f13856ac158b638d5', 'admission': 'installed_registered_public_owner'}, 'dependency_ids': ['dep.numeric'], 'script_admission': 'script_callable', 'restriction_reason': 'Requires explicit immutable source permission, admitted dimensionless polynomial branches and the original supervised Numeric runtime.', 'budget': {'max_work_units': 1000000, 'max_wall_time_ms': 30000, 'max_output_bytes': 1048576, 'max_ast_nodes': 8192, 'max_depth': 64, 'cancellation': 'original_job_cancellable'}, 'stable_errors': []}:
            fail('The current piecewise derivative declaration does not match its reviewed scientific contract')
        api, = current_manifest['required_apis']
        if api['capabilities'].pop() != 'polynomial_fit' or api['required_for'].pop() != 'study':
            fail('The added derivative requires the registered polynomial capability')
        dependency = current_manifest['pinned_dependencies'].pop()
        polynomial, = [row for row in catalog['retained_profiles'] if row['provider_id'] == 'polynomial.scaled_binary64_v1']
        if polynomial['path'] != 'plugins/models/polynomial.scaled_binary64_v1/profile.json':
            fail('The derivative runtime has no original polynomial registration')
        retained = json.loads(read_framework(polynomial['path'], 65536, polynomial['sha256']))
        actor = retained['backend_manifest']
        if (actor['path'] != 'plugins/models/polynomial.scaled_binary64_v1/backend.json'
                or dependency != dict(reference=dict(kind='provider_model',id='polynomial.scaled_binary64_v1',
                    revision='installed.backend.v1',content_sha256=actor['sha256']),provider_version='1.0.0',required_for=['study'])):
            fail('The derivative requires its registered supervised polynomial runtime')
        current_manifest['implementation_sha256'] = current_profile['rule_source_sha256'] = pre_derivative
        current_manifest['operations'][0]['authority']['implementation_sha256'] = pre_derivative
    if provider == PIECEWISE_PROVIDER and original_catalog not in (PRE_SERIES_HISTORICAL_UNIT_REPAIR_CATALOG, PRE_FINITE_HISTORICAL_ACTOR_CATALOG, PRE_C111_LAYOUT_CATALOG, PRE_PIECEWISE_ORDINARY_DERIVATIVE_CATALOG, PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG):
        previous = [row for row in manifest['operations'] if row['operation_id'] == 'evaluate']
        active = [row for row in current_manifest['operations'] if row['operation_id'] == 'evaluate']
        if (len(previous) != 1 or len(active) != 1
                or previous[0]['result_schema_ref'] != PIECEWISE_SCHEMA
                or active[0]['result_schema_ref'] != 'urn:gxtxt:mathematics:piecewise-evaluation-wire:v2'):
            fail('The original piecewise evaluation wire differs from its reviewed successor')
        old_constructor = [row for row in manifest['operations'] if row['operation_id'] == 'construct_function']
        new_constructor = [row for row in current_manifest['operations'] if row['operation_id'] == 'construct_function']
        old_sha = '8a3472eb69627481ee44fc8635a52182c70c264838d010cca52247ee8da6c1b7'
        new_sha = 'e6d08e0a63aa486424862615cf96f12d3a6dfc084ee11f8f11fbc0acd9c9c922'
        if (len(old_constructor) != 1 or len(new_constructor) != 1
                or old_constructor[0]['authority']['implementation_sha256'] != old_sha
                or new_constructor[0]['authority']['implementation_sha256'] != new_sha
                or manifest['implementation_sha256'] != old_sha
                or current_manifest['implementation_sha256'] != new_sha
                or profile['rule_source_sha256'] != old_sha
                or current_profile['rule_source_sha256'] != new_sha):
            fail('The historical piecewise validator differs from its reviewed constructor transition')
        previous[0]['result_schema_ref'] = 'urn:gxtxt:mathematics:piecewise-evaluation-wire:v2'
        old_constructor[0]['authority']['implementation_sha256'] = new_sha
        manifest['implementation_sha256'] = profile['rule_source_sha256'] = new_sha
        captured['piecewise_rule_transition'] = dict(previous_sha256=old_sha, current_sha256=new_sha)
    if provider == PIECEWISE_PROVIDER and original_catalog not in (PRE_PIECEWISE_DERIVATIVE_ALGEBRA_CATALOG, PRE_HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_CATALOG, PRE_RATIONAL_PARALLEL_TRANSFER_CATALOG, PRE_RATIONAL_QUOTIENT_TRANSFER_CATALOG, PRE_KOREN_PARAMETER_SENSITIVITY_CATALOG, PRE_THYRATRON_FORMAL_CHART_CATALOG, PRE_THYRATRON_CANVAS_CATALOG, PRE_THYRATRON_CREATION_CATALOG, PRE_FUNCTION_VIEWER_LATEX_COPY_CATALOG, PRE_MATH_WORKSPACE_TRANSITION_CATALOG, PRE_JOB05_POLYNOMIAL_EXECUTION_CATALOG, PRE_RETAINED_SCHEMA_SNAPSHOT_CATALOG, PRE_ALGEBRA_OPERAND_REVISION_CATALOG, PRE_ALGEBRA_PUBLICATION_GUIDE_CATALOG, PRE_RETAINED_FUNCTION_GRAPH_CATALOG, PRE_FUNCTION_READINESS_DIAGNOSTIC_CATALOG, PRE_BROWSER_SCIENTIFIC_READ_CATALOG, PRE_DATASET_READ_BUDGET_CATALOG, PRE_GROUP_ROW_DRAG_CATALOG, PRE_TABLE_PAGES_ON_GROUP_CLICK_CATALOG, PRE_STRUCTURAL_WORKER_OS_MEMORY_CATALOG, PRE_DISK_CACHE_UNLIMITED_DEFAULTS_CATALOG, PRE_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE_CATALOG, PRE_GROUP_READ_MOVE_AFTER_PREVIEW_CATALOG, PRE_SCIENTIFIC_READ_RESOURCE_LOADER_CATALOG, PRE_ADVISORY_CLOSE_FOREGROUND_CATALOG, PRE_ORDERED_PLACEMENT_DAAA_CATALOG, PRE_SESSION_INSPECTION_PAYLOAD_SINGLE_READ_CATALOG, PRE_CANCELLED_PREVIEW_BRIDGE_CATALOG, PRE_STORED_FOURIER_GRAPH_CURRENT_CATALOG, PRE_MATH_CALCULATION_CLOSE_CATALOG, PRE_MATH_WORKSPACE_DIRTY_CATALOG, PRE_ADOPTED_PREVIEW_RECEIPT_CATALOG, PRE_VIEWER_CATALOG_ICON_D0DF_CATALOG, PRE_CATALOG_SAME_BUFFER_7B_CATALOG, PRE_SPECTROSCOPY_OWNER_137_141_144_07C_CATALOG, PRE_CSV_SINGLE_ACQUISITION_D54_CATALOG, PRE_FOREGROUND_WATCH_CAD_EAB_CATALOG, PRE_FOURIER_ALGEBRA_OBSERVATION_ACF_CATALOG, PRE_BRIDGE_CATALOG_RETIREMENT_CATALOG, PRE_FOURIER_ILLUSTRATED_HELP_CATALOG, PRE_NATIVE2D_STAR_MARKER_CATALOG, PRE_RLC_ILLUSTRATED_HELP_CATALOG, PRE_CURVEFIT_ACCEPTED_HISTORY_RLC_CATALOG, PRE_CURVEFIT_LEGEND_SAVE_GUARD_CATALOG, PRE_STUDY_ILLUSTRATED_HELP_CATALOG, PRE_FUNCTION_BROWSER_RECONCILIATION63_CATALOG, PRE_FUNCTION_BROWSER_SESSION_CHOICE_CA4_CATALOG, PRE_METADATA_OPENING_STATUS_C86_CATALOG, PRE_DATASET_PACKET02_30FB_CATALOG, PRE_NAMESPACE_CSV_SESSION85E_CATALOG, PRE_PROJECT_SESSION_GUARDIAN1793_CATALOG, PRE_PREVIEW_RELEASE_EAEF_CATALOG, PRE_MODULE_INVENTORY_F481_CATALOG, PRE_SCALAR_AST_SUBTRACTION_CATALOG, PRE_WORKSPACE_WRITE_RECOVERY6386_CATALOG, PRE_EXPRESSION_SOURCE_CUSTODY_CATALOG, PRE_PREVIEW_SERIAL_F5DD_CATALOG, PRE_SCALAR_GUARDED_OPERATIONS_CATALOG, PRE_NATIVE3D_TRUSTED_OS_MEMORY_CATALOG, PRE_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW_CATALOG, PRE_MATH_GRAPH_PICK_VIEWPORT_CATALOG, PRE_FINITE_TERM_SELECTION_CATALOG, PRE_ALGEBRA_OPERAND_HISTORY_CATALOG, PRE_CUMULATIVE_M17_M22_CATALOG, PRE_M22_NATIVE_SAMPLE_CATALOG, PRE_M22_LIFETIME_CATALOG, PRE_WORKSPACE_CHOOSER_CATALOG, PRE_RESULTS_WORKSPACE_GUIDES_CATALOG, PRE_NAMED_MODEL_ENDPOINTS_CATALOG, PRE_FITTED_POLYNOMIAL_STUDY_CATALOG, PRE_FITTED_STUDY_ADOPTION_CATALOG, PRE_FITTED_PAIR_INTERSECTIONS_CATALOG, PRE_FITTED_PAIR_CHOOSER_CATALOG, PRE_FITTED_POLYNOMIAL_INTEGRAL_CATALOG, PRE_JOB_SETTINGS_READ_CATALOG, PRE_RETAINED_FIT_SNAPSHOT_CATALOG, PRE_PIECEWISE_ADDITION_CATALOG, PRE_PIECEWISE_PRODUCT_SCALE_CATALOG, PRE_PIECEWISE_PRODUCT_DIAGNOSTIC_CATALOG, PRE_PIECEWISE_RESOURCE_STATUS_CATALOG, PRE_ARTICLE_OPERAND_PROTECTED_CATALOG, PRE_FUNCTION_COPY_CATALOG_BOUND_CATALOG, PRE_RELEASE_SCRIPT_CATALOG, PRE_RETAINED_FITTER_PCHIP_CATALOG, PRE_RETAINED_FITTER_PAIR_EXTREMA_CATALOG, PRE_EXTREMA_RUNTIME_CATALOG, PRE_EXTREMA_LIFETIME_GRAPH_CATALOG, PRE_EXTREMA_SINGLE_ADMISSION_CATALOG, PRE_RAM_V2_CATALOG, PRE_RESOURCE_JOB_LOCK_CATALOG, PRE_QUANTITY_EXP_STALE_CATALOG, PRE_RELEASE012_GUARD_CATALOG, PRE_WORKSPACE_CURVE_CATALOG, PRE_CURVE_CANCEL_GUIDE_CATALOG, PRE_MANUALS_98E7_CATALOG, PRE_GENERATOR_PLOT_CATALOG, PRE_PLOT_API_INFO_CATALOG, PRE_STORED_FIT_SHAPE_CATALOG, PRE_EDITORIAL_95C8_CATALOG):
        captured['piecewise_rule_transition'] = dict(previous_sha256=original['implementation_sha256'],
                                                    current_sha256=with_derivative)
    if manifest != current_manifest or profile != current_profile:
        fail('The historical Function declaration or profile changed scientific meaning')
    if extrema_successor is not None:
        captured['piecewise_rule_transition'] = dict(previous_sha256=original['implementation_sha256'],
                                                    current_sha256=extrema_successor)


_FORMAL_CHART_PROVIDER = 'thyratron.ge_2d21_formal_v1'
_FORMAL_CHART_COMPONENT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'compatibility': 'same-scientific-sources.v1', 'profile_sha256': '48d3d75fc6eec3f213a8ee832f3194bd3b57a1f879ad6ece6a7391147fa756eb', 'backend_sha256': '606c2ce67eeefaf1912a63111cc77472085038fb4b8f74289e1b0f8d68177237', 'catalog_sha256': '17bcab59f631c24090e0bace54ed70ae12b04d5cd76c39d7f624955d3fad800c', 'manifest_sha256': '4041069cabbfa99ba4fc7786322c9b768f8becfcaf1101ccb2e98b6490198a92'}
_FORMAL_CHART_FILES = {'core/mathematics/ast_function_notation_v1.py': ((32662, '2175203830e4850b788aee9c31bbe9277a9bb65777e2d5ceaf5b726aeea2787a'), (32662, '2175203830e4850b788aee9c31bbe9277a9bb65777e2d5ceaf5b726aeea2787a')), 'core/mathematics/ast_function_semantics_v1.py': ((13124, '0730f25c68a48833db1dae05f9e5da03502876bbe9770d76fd5fb6ea9e83c24e'), (13124, '0730f25c68a48833db1dae05f9e5da03502876bbe9770d76fd5fb6ea9e83c24e')), 'core/mathematics/ast_function_v1.py': ((16994, 'bf8623abecaa5904f7778931c97715d9de9eb92472aaedd3e86d544753ba79f4'), (16994, 'bf8623abecaa5904f7778931c97715d9de9eb92472aaedd3e86d544753ba79f4')), 'core/mathematics/binding_policy_semantics_v1.py': ((7476, '38de4375b7559e6819d8f0ba38d0d3391d9d2e65feacf3bbfc28c05feb80e956'), (7476, '38de4375b7559e6819d8f0ba38d0d3391d9d2e65feacf3bbfc28c05feb80e956')), 'core/mathematics/definition_graph_v1.py': ((5252, '0ef7e58dd1980af1f081d2686807774327793dc99f915797d6068d7ac3d19ccc'), (5252, '0ef7e58dd1980af1f081d2686807774327793dc99f915797d6068d7ac3d19ccc')), 'core/mathematics/domain_semantics_v1.py': ((26807, '5dbd77da78380209be8a3caff7776ba3f5f5fabaf31451adf20819aeafe5976b'), (26807, '5dbd77da78380209be8a3caff7776ba3f5f5fabaf31451adf20819aeafe5976b')), 'core/mathematics/finite_index_law_v1.py': ((6092, 'acb23875b955b973266a5d3e1dc0090b754066d180ed4977158182d28160fb63'), (6092, 'acb23875b955b973266a5d3e1dc0090b754066d180ed4977158182d28160fb63')), 'core/mathematics/formal_chart_family_v1.py': ((2008, 'f308db7f41214ce3d3c615e6a2568996837bc158ea123b2fb24c77b1edb4d7f3'), (2008, 'f308db7f41214ce3d3c615e6a2568996837bc158ea123b2fb24c77b1edb4d7f3')), 'core/mathematics/formal_chart_function_v1.py': ((15191, '4958a643f542c79114a0cbddacce594e37a1d08aca2c75ada95ffb2f468bb4d7'), (15191, '4958a643f542c79114a0cbddacce594e37a1d08aca2c75ada95ffb2f468bb4d7')), 'core/mathematics/lexical_semantics_v1.py': ((10777, 'ce60ba80e13696aada0a545bc3ffe2a5ad1c7c4103e691b15dfcb8ec9049adbc'), (10777, 'ce60ba80e13696aada0a545bc3ffe2a5ad1c7c4103e691b15dfcb8ec9049adbc')), 'core/mathematics/notation_compiler_v1.py': ((36702, '0ac1e620bd33b20ef4660c1df76b1fa8bfd40627ed66977f8411a5b6078db5eb'), (36702, '0ac1e620bd33b20ef4660c1df76b1fa8bfd40627ed66977f8411a5b6078db5eb')), 'core/mathematics/ordered_scalar_v1.py': ((7330, '32f2616a99f112355c760a12db70fa1cb253e138b5c68a8d82c33e2d9807e6ce'), (7330, '32f2616a99f112355c760a12db70fa1cb253e138b5c68a8d82c33e2d9807e6ce')), 'core/mathematics/provider_manifest_v1.py': ((13090, '736cb615c3030a265b8fc3a50fd004f5e0dfe145a53fba4956338633c4647e1d'), (13090, '736cb615c3030a265b8fc3a50fd004f5e0dfe145a53fba4956338633c4647e1d')), 'core/mathematics/runtime/formal_chart_operator_v1.schema.json': ((934, '955164d4033bc3825c47c9f276b6d6873af622f1f57185f10097349aa3e5d0ff'), (934, '955164d4033bc3825c47c9f276b6d6873af622f1f57185f10097349aa3e5d0ff')), 'core/mathematics/runtime/formal_chart_recipe_v1.schema.json': ((929, 'c8a4aba4d8d6fa30bc52d91ae27b44fe4e438baf5f03d101e750486a9d7907d6'), (929, 'c8a4aba4d8d6fa30bc52d91ae27b44fe4e438baf5f03d101e750486a9d7907d6')), 'core/mathematics/scalar_semantics_v1.py': ((5933, 'd1bb01c66431917c6d80e9b8e23a4da914374d7fd40433378d5fc5f08e196ee2'), (5933, 'd1bb01c66431917c6d80e9b8e23a4da914374d7fd40433378d5fc5f08e196ee2')), 'core/mathematics/schema_dispatch_v1.py': ((18694, '50e79d1478737ab7907fce9dad7467046d717bc7575800655399fffd7da8735d'), (19198, '58ef6034db64f1d014d187e56e1d423b73cde49796a0547c88ebbce30859b93b')), 'core/mathematics/source_projection_v1.tcl': ((5531, 'f6afa1cff917e2e4c474eb4477a2666eb8da7c24dd07d0511e79b335fe00264e'), (5531, 'f6afa1cff917e2e4c474eb4477a2666eb8da7c24dd07d0511e79b335fe00264e')), 'core/mathematics/unit_type_semantics_v1.py': ((17869, '950f29c0acc38476fae2956158b65289fa7c68ef9e91b95b7c5b0f770f4adcca'), (21952, 'e70c151681f82ee205d612ca0370fe173d5142e66156b157dbee00dfc9ce9ef5')), 'core/tcl/unit_registry_api_v1.tcl': ((33053, '1a388520c911ad336bfe777dbd77256fadb1b50586ebf77ddcadc42d0afb26ef'), (33704, 'b818c4a9eb4e02cd21493947394394a7fdd7911c1a4d5ffa3d95d5527a005d62')), 'core/tcl/unit_registry_context_v1.tcl': ((5069, 'd99f546940f48cd56273d998ea1e296c1a1311fa6b73c1f2463dd4e23f466888'), (5069, 'd99f546940f48cd56273d998ea1e296c1a1311fa6b73c1f2463dd4e23f466888')), 'core/workspace/libgxtxt_workspace.so': ((9552864, '6947522d84952d70b81b187d09f0a149086feb31bdceca1bed11fec2760f8eeb'), (10463600, 'ab9ebc7478f9116bcf997efaa5222d5f83b090f66c044448e65f074521856e35')), 'plugins/models/thyratron.ge_2d21_formal_v1/GE_2D21.json': ((1310, 'caf4bff786f37651a9c865312376cf112e1de7107815e1cd212241c7d49f944e'), (1310, 'caf4bff786f37651a9c865312376cf112e1de7107815e1cd212241c7d49f944e')), 'plugins/models/thyratron.ge_2d21_formal_v1/REGIME_SYMBOL.json': ((1299, 'b307167fd75c01f0c38ccab299006334f3973837ad390370c627ba5806c72c38'), (1299, 'b307167fd75c01f0c38ccab299006334f3973837ad390370c627ba5806c72c38'))}


_FORMAL_CHART_PRIOR_CANVAS = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'd3d259707b6eee119147a65c3116944daf188defa90b7e7591101742e833e0fd', 'profile_sha256': '7d0ac20d6bfbeccf1e05497d05e191a33af6e5995d47919c9d6d26e874911be0', 'backend_sha256': 'f15e40e6487111d7141e17f445cf62ecacd12b58d56814a7d49f93122bc534f5', 'catalog_sha256': 'c44c168f8c072380a16ffb59078c5480b7849bba91e508d4efe7dcc977d3477e', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CREATION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '28fb9cbe6159f544c106288451ff3361a8a9d1576f7230a3611382ec76e680e7', 'profile_sha256': '27937ffb0924db18a43ae03770e6f4464e32bd9f57e82e22de2a17079fea96d2', 'backend_sha256': 'e67a020398eaeacb76ebd37ee7b93d397b5fa3d411529326fb0f685601c8508a', 'catalog_sha256': '1110eb58bafcf92474ff8bad982aac6d0f62d5c54f0f1f164ed58ba391df4b9e', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_VIEWER_LATEX_COPY = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'ca25ad93800f12e4269efa6e9ce301309e51df53d4ae4f59d58014c0bf733457', 'profile_sha256': 'a61e39fbb32f1ff6eeaeb342e67a04cfe0793c8813d257cdff98729dd109375b', 'backend_sha256': '163ecbc12507066966e0cf911ccdbdfff65366bc73fbe68e59b34ad15781ca89', 'catalog_sha256': '249666b09b442ef1324081737d87017133b855e5a037ecebacaf5084b8de8cfb', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_WORKSPACE_TRANSITION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '546d52f5a54e6be3abd0ef4ef81b149bcdda7988f3fc7e9b16d4326af2a528f3', 'profile_sha256': 'a25c57e74419ac1e6adb812ab8e9a71999fd19a1e31b72b95a0b6bdc095eb965', 'backend_sha256': 'd468e7a8f5ab069ad8d542a76697d289272b378c97935e1dfba6a7099dc16ce8', 'catalog_sha256': '190b17f3025bcda1beeb447990ee1d8f56b8d219000539d428cd6cc6b2a02061', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_JOB05_EXECUTION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'cae1740c10a6cb52a7e85c747a06414b76a4551280eba89f6e4d375efd96331b', 'profile_sha256': '86d70f541b5089c0169875cc396e98c17ed7e2e6c22aa1cd656cdac25fee30d4', 'backend_sha256': '8cbb78c6a1d9a7c3b988a78bfe19c32a44ec0f3e57715fa08cf9847a21462f01', 'catalog_sha256': '79d56d4b69c3bd7b90066b15c858def59ef9e78a33276371fc7270fc9a7aa2b8', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RETAINED_SCHEMA = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '514bba1512350312b9b2ff11f444d84f2c6592f03de6dcc42ac2e7dff56fce99', 'profile_sha256': '129207741f8542f315ed89164c8c93d0ce9c923e2512b08631f544df38d4f66c', 'backend_sha256': '4bd009f4bb765f2db1559ff66fc9c3ba391f044ca32c26f191eeb1f1188fa360', 'catalog_sha256': '140ebe24a998f312266b40625e49342fb0a9aebd6e9e9c0d7816546044b6281a', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_OPERAND_REVISION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'c0004eb7ddf40058e6f6cdf1e33cb89d0d8e2b0a568c3d2ffdf7ecb26bc65228', 'profile_sha256': 'b677e39fb23d542f67cddf37922c264a2450528d5e84b91132b2512a8f545927', 'backend_sha256': 'ef3262c2ab0fc28680f235e9ff304a6070b6a584fb3918aefc575e968654ee0e', 'catalog_sha256': 'de401de356fd1f9d924610f8245e49d869817784e8b9f10a72d7ace48d25a51b', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PUBLICATION_GUIDE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '9f62841511a5c19cc64eb5d7ccd53469207bdaa75aeefb4f64b57d0f786f39fa', 'profile_sha256': '5558946c6b26c667cb37c0cb9c82e07d5f562c753ffa531649b4bb05cd28e566', 'backend_sha256': '28a26159bf2d6c28f10741cf05946bb1d798acfbbb92275fd3e5601fca3d5a9f', 'catalog_sha256': 'a51a7c2e4ffbfb92805eb5b0f7eabddc144e5bd78b4e5824f2cff7b74673cc82', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RETAINED_GRAPH = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'ecaf46bab26b6222e47de3170430b8118bc0a6be257ec06c2b5219f749b9cfab', 'profile_sha256': 'c4ed9556d95ddb2a68c3e133cfc1e6ea7380d7ba093ce5e97c9ec2a435469a70', 'backend_sha256': '3411469e65cb619af2c459179ac135685037621a1158a4a021059a3af8834162', 'catalog_sha256': '7785e65688a8103ef6183e95552c0ee0ec47fa6886ae8420832663d1ff03212a', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_READINESS = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '9d0ff4415865e58eb42595b682e169a09176beadbb091d6f03abf494129c620e', 'profile_sha256': 'ba204261c3fe136dfb9e3a431b596171f013efbb0f9798f90059e7f7c64c97b0', 'backend_sha256': 'b54b8f9e72ac6e7e480300c137cd7ba9214098f9a6a8cd654b962d26988ff41e', 'catalog_sha256': '37765a6c203824e983002747c329ac5fb76b3a749e5ca25a6790268fe4a578d2', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_BROWSER_SCIENTIFIC_READ = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '137e507df92955ff8b1af71619decd6c515437e24d7d72b8ee4d889b921fb985', 'profile_sha256': '837c71fed6ad7452bc18223ac8f697a2172945e0eccc43d9a1e36ba016ead4ef', 'backend_sha256': 'bd2615bd0c4648078e64d35c8c2849326e62710e98fda728e6fd054ebf9b7a29', 'catalog_sha256': 'd038c29fc0e8ddb7a2fa9abc953b458379f57b3cafb89edc7b05333aea72ebd6', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_DATASET_READ_BUDGET = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '094c43b5966f01568cc2d2510dd714e2b50e40022a0b61fe9f53b1d9770516a7', 'profile_sha256': '1c755ad9c6d89f270d2264587041b0b1c28e4096834be13195b7b3722bfd4f6d', 'backend_sha256': '308c32cc7aa863fa47f64b6d05c35734275d76df4866ba398b978f321688d6c8', 'catalog_sha256': '7062ae30d8bd6e44a83ba1af569422d36cad1b9e159aa8bc0318a7588250eeea', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_GROUP_ROW_DRAG = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '31c26a70b2af0ef664a2fa26d66c586e68da55727c05d41894c3526cb2c87298', 'profile_sha256': 'd076ae01b2436f22ada6252b9e2a4c3a0b528cc83a4ce0db4d684aafa6b29000', 'backend_sha256': '55e6fd64c911d0b42f7a0be16fbb4387b0ec429f59dc803c04de4e25e476e229', 'catalog_sha256': 'fb3936944b540b719bd2b82780f319b575a52ca49169502752e78fb0cbecb4b6', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_TABLE_PAGES_ON_GROUP_CLICK = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'cc44518b9b6e0cc5aa295d9c601e6a1c95a33fee202da6ccea29421e6ab0b79d', 'profile_sha256': '49a5cfed26dbbdbe83fca4970b96abea427ed1fac3bd5a743a187cb0ce83202a', 'backend_sha256': '4821bd941bad4a42975af95b49375a0e6e4c839780eaa39166ebf1bc2f3aa272', 'catalog_sha256': '6ee9843b1d4effdab9012802fc244a283aa13c938681f5006e3ed0b5b5d1d258', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_STRUCTURAL_WORKER_OS_MEMORY = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '01093f95a8c7e18d901d38fbc82ef6860724caedcc93cdacfab16b53ecff93ba', 'profile_sha256': '06aa80c79263414462b3e0a99696e1719bfc86c091c5edf248b845321b9a9747', 'backend_sha256': 'd04f71ed47b58c939b1d610617c877b1ff7ce21160a69b385b37d0d0f09ec5d9', 'catalog_sha256': 'e144f6f438e64adcc76498358d1b89853408ff80631139203394fa1bb482afd8', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_DISK_CACHE_UNLIMITED_DEFAULTS = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '9f0dca84e6c60fcd99836c7ec55f42a5eff1629bd5d6f7ea4b4cb5e5c494be45', 'profile_sha256': 'ead4323efd1784b5d6f6009fa51a27b61f16ff19961292dd3237d69af3b2eb85', 'backend_sha256': '8976cebd840b22d9670999d2e7f69e8b719d82555f540787e99c5f045e07c2a8', 'catalog_sha256': '7f6132df7d74d60d3de3c8c9a308334a1e90045f00bfbfc3b7335c8c474b8956', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '2712150095c707e27f83cf08c929b64ae45a0ed6c3dc087f7a6bfab52c692226', 'profile_sha256': '564f7d95b107e006b211ca8b94860c37359e092b2212bf57f774bbc82993bb0a', 'backend_sha256': '60aacc133b4b5e86f0c9b88e73d5a6afe6c4b432f6ad20796dff8be6bec5dfe9', 'catalog_sha256': '280b72b2d212c14208904d992df130f064f02664a606bf46a75c4d516bebac8c', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_GROUP_READ_MOVE_AFTER_PREVIEW = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '8a182206e71c29a7a5fd0c2e35e1e80889def4391cc9c92416bac48fb9647511', 'profile_sha256': '8c42bc173c561bcaa4fe2273d9e8bb6278970cd9ddc4da9e681b6ad9aa646155', 'backend_sha256': '35b1121ff09d2f877bf56adca17bc6ec38d274fcbce3bfaf785ee2e4cc7d6dc3', 'catalog_sha256': 'fb891782119548a2fa2186f74b14e4daf36107ea965bc78ff7b4b440ca2712d8', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_SCIENTIFIC_READ_RESOURCE_LOADER = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '20a7557efba9259290621c96d50f2f941c7c9b473eec84bbae8ebafb9117aacb', 'profile_sha256': '59a4533f1750f4e750ea1e6c260171f5eb034c26b7f0a76dc885268c8b3692bb', 'backend_sha256': '8146f95eb0c79fffb4c57d6a5ceabdfdd68c291c9b29d7e1c26e76002104f7e6', 'catalog_sha256': '02a6f504349320dbda2912b188aea269d3936bede9ee66d3c1167dbd2cf4d5a5', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_ADVISORY_CLOSE_FOREGROUND = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'da933db2e7a88360aefffc4f9e631fd3ff5748fb521611ef2b19b77c0abd566c', 'profile_sha256': 'd1d708656195696e5ca473f4cae0f147dbaa9c98706cd0cc3126f6b76f8e7fed', 'backend_sha256': '6805711333aaa550f13d13511f6e450b4337df0fcbf676a40515a4c2fac8d6cd', 'catalog_sha256': '348c06dc9ecc5d544a4ed7686e5b4ffbed86f97f9d59941dad93711a5dbf0acc', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_ORDERED_PLACEMENT_DAAA = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '049638a908db1356c104074e2ed9aa368ff6490e160b7c9aaf45676620ba701c', 'profile_sha256': 'b882a8f42e145642dc78b2fb6e849eb32777f3304c3e7ffffc4f3589915e595f', 'backend_sha256': '8bb718a7284280203847ed3cc36e3bee6a9dc3f5243e29de565dd0f9d31c695c', 'catalog_sha256': '57801c73a44662239cd9774b43184353095f5ee2b9412498a3a68eebf4e4d995', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_SESSION_INSPECTION_PAYLOAD_SINGLE_READ = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'a24555e43b660ece3ae32e1dc2f58781d072f7e9a422e29ac374d280a5c931c6', 'profile_sha256': '1c32b457d7e763188b8fb052a292d34a668672d079a613c2d465bc7dfffe1c59', 'backend_sha256': 'd1ad350daa42d07b4a32b316e462fba1e57e5226144451b953586e1f23200441', 'catalog_sha256': 'dc082ba28a6850e34b185e72707f431d62fd42830e70912eb7959a873e473340', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CANCELLED_PREVIEW_BRIDGE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'f5e6e43fdd47bd9788115179ececab3cd748b56b5e778dffc6630dc74d5c98fc', 'profile_sha256': '3823b27bbbe4d077e3407b9228e32599043ce8dba8201a3eaa5b6769b4f14015', 'backend_sha256': '166f81078e6301138897f19ef8d8c7c4e920b205220cc4560df6e89d4f00f608', 'catalog_sha256': '09aaa8c4dcaf0fc345ec5e1f5f72de01b71f60346c33bac83836da57f99256e9', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_STORED_FOURIER_GRAPH_CURRENT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'd61919a410b482c70f495da7c6b90ab311cd1ffc8326268ce0feba0f1e2ac27d', 'profile_sha256': '06abb5ee043e08e19d215f12eb0e7b27e1336d067847175416442ccf5acf589b', 'backend_sha256': '0a5cdc041bf141fcd934b190ee9a1179341b8b09ecb6c5b8ee38b68c2c9a6c28', 'catalog_sha256': '38fb3699da7ddb66dd2d12eb634caa27ec5026fc35fe86ceb067bc9bd8ae0db7', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_MATH_CALCULATION_CLOSE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'a641dec823f0c6dbcd4c974aa416bd682091abfef92eff495ec68122f430b3dc', 'profile_sha256': '7c5166f2d8a2e32ee8bda8f47a2440d3160d176790fe6b086541ebf963efc0b0', 'backend_sha256': '5d398169f00dd968613a5188137739e2976826a348c30a89587e7a7f92c3587a', 'catalog_sha256': 'fa723d0b3457d6d4584fa247e318075b78d288b65016145e486bb09eaef6752b', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_MATH_WORKSPACE_DIRTY = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '00250530b40765c1da244cde60dc0f176bbaa7926a2273838b6bd4690d65247c', 'profile_sha256': '06bce03d50c785fe1400d19aa3015df63418d2214dc75f04dd857044466f9a59', 'backend_sha256': 'e30e192bc72fc20ce54c74d9e837f4be6b590e3bb081e84f8bd55614ab557465', 'catalog_sha256': '36b01c5178ea44859626400c26bff020700872e12ee1a3ec76ed75eb4c4936c6', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_ADOPTED_PREVIEW_RECEIPT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'bea17434f23c6559bcaf824e7e19b9d99c92ef767e0478a6a4e8fffdcd7772cb', 'profile_sha256': '0e0824426ea6687b8d8b3a31b81a7f8ceaf6460326f4377b7de797b31e132357', 'backend_sha256': '5577f4603dead5e47dd2c02b952830a7ca7b3f6f49fc792781bd4ae389d57f97', 'catalog_sha256': '86748a571871b30c2a1a67266e83c580745632dc332367ec97b26a75824b0f12', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_VIEWER_CATALOG_ICON_D0DF = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'c7d59afd6aa9acf4879fa1d026da4b9c826697710659a2686d38d11a3fd18578', 'profile_sha256': '9fb1ea1e360bfe28c4f534e7635caa4ffe8f06899a13a01975a7668a1bece6c2', 'backend_sha256': 'bc6811b7411efae971464000eb93ed67e7277cd96d6f45d72aeaeba6869cfe5e', 'catalog_sha256': '3cb57c3557051f4418d3acf2866f48b1890cd5ae338c5fb15895a5b408158849', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CATALOG_SAME_BUFFER_7B = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '6ed254cdcaa75885677f6c14435eab21293c2c3e34454a2f8c5f3d7ff2162b19', 'profile_sha256': 'b1db881ab3ea4df1b31a08ba05e319c6c2f0525829e650f2732711a7e7e76dde', 'backend_sha256': '8160e8dfac5c50ea6127ba26c5d49f3c6831563b6405756230097d8ebbed12a9', 'catalog_sha256': '5c925bd1d49c01f3b7d48186f263f906309638dcdd6da28127af2a6a70eb2152', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_SPECTROSCOPY_OWNER_137_141_144_07C = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '2fe4c4f7eea64c08f07ecb8bb5554d91c4cf186db26cdab877ad9ff608141c8c', 'profile_sha256': 'fb75ffce1d3c4f647b584c971b188967e07e44cd5908abdec80d6449c2ac22ca', 'backend_sha256': 'c5e4a247bf7044a88c7d96a86a3febc8e2728552ea08f3de4c2b2bb5f3d9810b', 'catalog_sha256': '504d917bbab109e00575f3269e07ad63dc680d500962262a6834d7126fc9603f', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CSV_SINGLE_ACQUISITION_D54 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '5779991a61f7653ffc39c77317c15cdfbd0349a5312dbc6687b409d6943c32ed', 'profile_sha256': '502728c554f8deef097b4bad277f90160dba3bbcf03ed36bfa67406cddd5bdee', 'backend_sha256': '18f47fb5470df956f984a59e7915d3bce54bd9b2bcfdefd070b9837f0ff3cd98', 'catalog_sha256': '995bccaf5eb294d16437702e1225a854a06178aa9f5919b42330cc3cfb8284e4', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FOREGROUND_WATCH_CAD_EAB = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'bf121153a927dc4a755fc4e7ec7e30d999766244c1b1cdfbb7ab33e7b9aba509', 'profile_sha256': '196e13e623b000e21ea9662c312f24612521ff68ff4fcbfa78a701dd08819958', 'backend_sha256': '36394e5632c9fc77699eed7c0ca65b2953e0054f4f4b3a0464309ccf3300d63e', 'catalog_sha256': 'ce3cbcfabd32171673ae4db1e32bde14b0691e74c0b1118763aeeb378831bdc3', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FOURIER_ALGEBRA_OBSERVATION_ACF = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'acc31109f24e4a5b0d432d721a185067672e1051e2f390b38da43db511b702e0', 'profile_sha256': 'ea8848df718177a495f84a5cf5771b9d3c669c307f1789cc414e1c867d3e5a2c', 'backend_sha256': '18a251b9776772bfc793347dbd8b3b8052bee1cd75021b44f7bd0680962a9575', 'catalog_sha256': '5ef5d8f46d89052326c9d352ce10b2922a67d17d4430a7e74c019746ef651e44', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_BRIDGE_CATALOG_RETIREMENT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '1afb7786894eda3f0bed57611b0480f2896a66955ccf0a4584631ff043f45072', 'profile_sha256': '46573a7d255e2521e04969a7b7ae41c1baa00c55d3fb74a7afc4946f20ab8760', 'backend_sha256': 'fb6b039693717954d9029d7c29393adb461b9921cd29772bdf7a9cd8d95ca36c', 'catalog_sha256': 'a8194434262fb2ed4cdfeae8f346904116cf4fe7da38bc0469d6ec03da78df3b', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FOURIER_ILLUSTRATED_HELP = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'cd472b14998ebe0c4d91a3b7a901616bbb0db46f1b41a35fd2774f73a81a2eac', 'profile_sha256': '90ad4ffbce05928e80ac543c32c5b9770d5db30f0034bbeebd6266c7370bdc62', 'backend_sha256': '8b8d8b48da19a77716299bcb3d0126f0368ab176701e8cc4385d46619876a9d4', 'catalog_sha256': '5ed069e404072291404b27558bb37a8a2163cfb9e64a7daefafa2367ca78e655', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_NATIVE2D_STAR_MARKER = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'd6fc88c4812aa035ccc4da81c5bcbe46ed11f261e6c0333e21ab46c85eb348a1', 'profile_sha256': '8ea56a5dfabc4851ab8b0d74dfe59787d0f47d8d458ef1f2cf069329480bb7b2', 'backend_sha256': 'adb7eae062e67644c0c69c538a8f3575546459bf9c9f548a61ac3b320f3fd494', 'catalog_sha256': '0fba19d9898f1542ed8843b8e7ef91d68bbfd06e6406b8291884720f4c991442', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RLC_ILLUSTRATED_HELP = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '38d3219af81905e33d772e3d777d2f5ecec16721a3ba03ca2bc117c451a0381b', 'profile_sha256': 'b6cb2d4c674c97a4ee0330a14b82c43fe0dab81b246b7ff4f26b377c6052a77f', 'backend_sha256': '3a7ec810028e965d5fcbbc9f8e31096c898577f831bc0c7d8aea456bdca1572e', 'catalog_sha256': '84f263636eba30456f416a1fc0cb4593fe24e0fe0145a35784fde98b1612622a', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CURVEFIT_ACCEPTED_HISTORY_RLC = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '3901f86952b341d6d0f6b59d98c55ac6b2f37d7dc8043866421c4b806ac4d4f7', 'profile_sha256': 'd3881316dc7baba669ee3cdf42b484e84eca465da21680ba71d2229f71ce54da', 'backend_sha256': '36bfe9d027a20c902a03aba29224fdc4a57a4fdf70f3fdcc99ad0a91ac5016db', 'catalog_sha256': 'ea8081903d762863d05f84e820db9a1ab009c83122274ac66920a8839704096c', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CURVEFIT_LEGEND_SAVE_GUARD = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '53f723a4e5089cb242a85ea5d4537ca815709c2d31d48a7892b92cc1d028a10e', 'profile_sha256': '0565edbf6ec74708ea2d1cb89742e8adb481e05e4c6b9724d89fe0e78eed330d', 'backend_sha256': '7e07759dd77d0e7be4cc869688dbcd8cf4f509c8d288d0418efb044c2a8b8766', 'catalog_sha256': '8ecdc3389ca0dbba1a5791d8dd6a485593fc54fe94536e600954615110bf8293', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_STUDY_ILLUSTRATED_HELP = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '17bb5bcfa20935f783b8b2afd222f514bea017f0ab1debb682dd8cc83849face', 'profile_sha256': '3185764ab1e59f472a13ecb76bb780166e8d38732bf5881d7090eda55e590070', 'backend_sha256': '66b83d3ea1a8d6dfc021c31e36aaba86c45b458cc2141817b1dca2c2dc18478e', 'catalog_sha256': 'b2881f0535d8fe188a90d4d95a7680f0e21d290478314ce38f36e0eaa2ff6b6f', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FUNCTION_BROWSER_RECONCILIATION63 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '03b50e44ff5cbbce9ee32d1de83db244ff7e0dc42166ff4daf006dbfeb405822', 'profile_sha256': 'fff90b2cae3000f93aacd677beb646843e57730019cd64deb8857efac1c36501', 'backend_sha256': 'eb45a789179315b2e0704fb99b5f507e47d8c6a5b847bdb5c11e001489bd44cd', 'catalog_sha256': 'cfb94bb4f8fa5690faa7e696e42da7485f8bf0cb5777f4dfbf5adf7584b3bcb8', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FUNCTION_BROWSER_SESSION_CHOICE_CA4 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'f55a0cf04a968c163028013935f1af2eaf005e212641c198d9ffaba59eeab64e', 'profile_sha256': '10fac4e0314307a92cd8c42fb3e8438bed830649756da53c744668b4f1316bfc', 'backend_sha256': 'e8b2076c472ee24871e8b18656f2ca2590ef9b64abaf144ef0ebb8761aca777b', 'catalog_sha256': 'f3ca3017d2aa9d17a2f93490bbd5da3ce5c2c865d2fb4e0981f9519ce7f253fd', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_METADATA_OPENING_STATUS_C86 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'bfc9fda060d45a49b5a5dd05dcafcf622f91063eaa6b7234b8e60af7499abddb', 'profile_sha256': 'a73e43692970c7078ec692bcf39f3a4a69d126ace3518631a7feb8f0eedef5d8', 'backend_sha256': '10f0e95bc5f28eb393db349d20169b3dc21f1fa1f859a8e0716f46c182c2b6b0', 'catalog_sha256': '9ffa7361d707a3245bdaecc7c47e7c0c4d3084f2cf3411adc044826a489086a6', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_DATASET_PACKET02_30FB = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'd28dd98695601c282a67508ddaf201196c3e0c83e027efc2de2f6e11e749fc26', 'profile_sha256': 'b90ec5e7e70471c70aa50764be840e1ed2093a51f596b984f994141540862e8c', 'backend_sha256': '1b22fa76f7e7beafc9e052111911e1eecd50a7a33822d0b56e4e5e625e8ced66', 'catalog_sha256': '0da6894d1109262dc12b3931e81db053de61b8f8e9ef3756dab6f310456fb97a', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_NAMESPACE_CSV_SESSION85E = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '4af97f4e3856ede1b2eddd91202f03a2b258704ab2b22fc5336a314b20e7e844', 'profile_sha256': '5e638a4987267e5dd166a29988c411299b963e469c5b067a444924cfed60e9f9', 'backend_sha256': '58e2fe03996fc44e7f0698c48c5aadd3ffcc897f86f3f77f4fd0a1ec054eba6d', 'catalog_sha256': '31c226edabe754baba67f8c58ab5ebd78097a0da228d787233997062d25b16bc', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PROJECT_SESSION_GUARDIAN1793 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '4b9c5fbf522bb2d185be72a3c2d9d5e0db46a680daf5230de1329df6b497ab29', 'profile_sha256': '5ed9843f25986fbd48952e4128528e4402df129876132ddde8d36f8bcb13c61a', 'backend_sha256': '09758721f680ebcf88ea6366385e3080839327cf3ae6cea639dcf00a97247f71', 'catalog_sha256': '26382e2e125d50547f800e720b3169ea445110ca0f84dab86fdbbc9f326c9d46', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PREVIEW_RELEASE_EAEF = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'a95eea6666194dedceab27045c43ed579124897948e3290ea2a685d0717cef6a', 'profile_sha256': '7cd77533f9e2470a379441f1a17ca4dc100df90157db91ab24dacce6f30b472b', 'backend_sha256': '2cdedd54500b1b0823b2acb93d0739bd1d8296ed2ffbcdbcd46f308d476bd372', 'catalog_sha256': 'b072730b5ad09da1d6c2f6149de2718daabb3ff502e63cd4610a6f2802ab4e36', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_MODULE_INVENTORY_F481 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '59d1b8cf9a7041df3f25ff3d32b4019ae51db2cab4b40c8495ca8738ea1f12a2', 'profile_sha256': '3bbef4192a39ef6e30f586aa396a8894ce91ab149ba71852360390ac597b13c4', 'backend_sha256': '8686373b404523be85a7482cbac14e9814f10f722544403800e135e2d949382f', 'catalog_sha256': '083c3f24952c951e3c1b34a796abe6d97e5960657879f4bc86000cf05d4071e8', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_SCALAR_AST_SUBTRACTION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '03065594937d22695a3c1d842538aebabaab7ea9aa6f992a61dbd34a0c87fcd2', 'profile_sha256': '0293bd1b6c663eaf74227f09252a5ed82f2b986410e718c5f483e9a564235701', 'backend_sha256': 'e5163861df8dc2b621a459b3c69a481863cb24104f9604ed3336e595731f0380', 'catalog_sha256': '81206896c0176649aaa2646cbd5fcd47afea6b55da365704c1078dba880d4bf4', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_WORKSPACE_WRITE_RECOVERY6386 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '73df862d539c56e649298caea502ac575b8ba66f404c888b21e6527454e0723e', 'profile_sha256': '3b83c896d1891288fddc64d471a4e3698ee3df20ab502265751f429ead01db38', 'backend_sha256': 'ff35e3e8ca222b236f794d3cfa4b3adf796744c5588d7f445104ae589778825e', 'catalog_sha256': '0e541f25c9679dff4f4b554e0e462e4f8b677319fc43136d0548b4191e30d81a', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_EXPRESSION_SOURCE_CUSTODY = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '29253c60db5677057e6ef50a14e633e524b130a8ec516f3925593c7fdff4b2c2', 'profile_sha256': '8c2ed3047a6c4d73c2a9ee08bc4498689a1a587c84fd4a024cd804ec42d66feb', 'backend_sha256': 'a6cf404ed70b4e5181b53887b1c718bc0e477b88dc39c710327f59a574089cc9', 'catalog_sha256': 'a48b1ea6b5876c28536e98fba8fa098d6e39cdec9670ef43d05add6906568027', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PREVIEW_SERIAL_F5DD = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'e6cf6a1339008cd57001c3af6ee74d3e76385d10abd627eb643ebfd3a068fde7', 'profile_sha256': 'f8e5c82443c4d41fc09b23677d360fa0aaa10d43057cde2146682fd0e66548ea', 'backend_sha256': '791cfbed336b5817e9526de66f0cb3af2fb7ab36d5902aec1e1cc436bfdc0b48', 'catalog_sha256': '00e27cf37a69131db23b8bcc0ff353b11196ccac6c57916163eb44bbaa9921b9', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_SCALAR_GUARDED_OPERATIONS = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '1a47de99497b159aa8c8dc898a47709164556573f28fb60795af676890b9a0dc', 'profile_sha256': '0e3adf05b64deaff138f2343e11bd41513110d1ad8477922b240c022fb390869', 'backend_sha256': '86440507adc4fd43ad94e7da1843785cc6d171a423e5b34f034722da4590fb8a', 'catalog_sha256': '5660755d5d4edf5dfe82559d40517012ddbf73efd00989934f6b1d1781879121', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_NATIVE3D_TRUSTED_OS_MEMORY = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '12300aca8d8117d1fd3f9bb4ed63abba6d3689d2b20717c452366c681233fc07', 'profile_sha256': '7c8052c4bea9f3a29a12410c2da5b997eaab5666ff5769f325e318540621d691', 'backend_sha256': '70fc083c0200bd24f00ebb26c47842f653591b28bf91787d503178d320bdeca5', 'catalog_sha256': 'dc91a50b521334a8b6ec05e30c2e14b403fb3b36197fea616059492eca0ba533', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '1f31c5dffde093b6a12bb7c8ba0372c3cf0509f8d790c28662f1f67271707adc', 'profile_sha256': 'a70838cfd719fcdb615e87212beb9036fb50a5c8e66183d431d382006b811776', 'backend_sha256': '39a4b35968b4d902f921624e3b8a953c1496576b3487b9531c10b4147556406d', 'catalog_sha256': '18d584953621019115917318bee97650dc23f16dcf58d29601bf7b46231c4c15', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_MATH_GRAPH_PICK_VIEWPORT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '08ecb8141f2997063a6357f0c1940265a2b4a27651f904657be98ea455e00f13', 'profile_sha256': '0d18c053474caf36574e7ed907f205b8ff89d147eb41aaacfdff1819e41d7e03', 'backend_sha256': 'acb58848882383debc71cae300aabc1c72b59208e6cb9022880f0e5f2b29b543', 'catalog_sha256': '64a646127ff8c47c376c500c6ed1b399712e8701d5ff86cc0b68397d0ce7231f', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FINITE_TERM_SELECTION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'c7bbde251b826334ecb51d96f96969aedd85a68f1e69831babb94bb5f4e5752f', 'profile_sha256': '2464801a50090b9fbfe5f3d60fe7e9c8ef0db62733a4d59cef0b94ece015e312', 'backend_sha256': 'cbf080219723d8906dc758a0fe816be564bd63b2e113a3bf76cea79458fb690b', 'catalog_sha256': 'e3860b899ebf3a4d1af4eb53c06129f3dae2406f57741041c054d554d76ecaa4', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_ALGEBRA_OPERAND_HISTORY = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'bd9da1a8377c75e1e263da59e489c5b2df304c01be2698c89db73af57d5c9f4a', 'profile_sha256': 'cbc8ec200f5dc8f1f594bfcd403a47286f0e4bfac5c3024763a9dbb3963b59b7', 'backend_sha256': '52c6a9fa1f30be45ca47dd9a887c368e8864f3f58d934a62ec06233514d660dd', 'catalog_sha256': 'c0c71bc0a4252166e1e7db722c0f766066203d77a0c7e2b563319be431322af2', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CUMULATIVE_M17_M22 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '0933e3512769208542963c835cc9416dedede8c10a1792646c28adc0ca6c8f79', 'profile_sha256': '98febdb944c1c1c24e55c6f6ab0ee78ab84be270e8594ebb2171ecdf1e3dbd93', 'backend_sha256': '9e770d82a7cf48010d85dc14aaf90c0cd9003d95ff5eead47d772bfa72626f97', 'catalog_sha256': '7aea0eb75608e45e2c38f48ff63542fb5faa17ed1f2c31a86d2ac126fb0653fc', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_M22_NATIVE_SAMPLE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '7c4de869fd616da3f593b5e6fff8998adb491677f5b510fd2d55dcb92848da92', 'profile_sha256': 'df76542d2340c857269db4d432f8c165e0b5c208b6d5728f29c713726da0e238', 'backend_sha256': 'f860314393e7bedf917d0093bd724fdbcfb85976daab5653dbafb47e709140b9', 'catalog_sha256': '3ee62755e9839a670819fb30d5881204f713c48618f517f1f40f1ee296377e5c', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_M22_LIFETIME = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '2e04e5223d96b0801e6c73d1c0602379af1a57ae9c7a061479727a753ce06389', 'profile_sha256': 'b26720ea594791e0c87630ecdef194be432853cc8b2724a4ee22adb7cb949087', 'backend_sha256': 'bf94b4596f67970bfbfef459d5f833260f0fc38e25a33148c8780db45916a74f', 'catalog_sha256': '3d958ea2e853aded28dcde084a401d388677f26a5dc7e2d27f87167b78e12040', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_WORKSPACE_CHOOSER = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '3c41b2e780f8917dd5b33b663a2696ba67aff5a1fa013332e02544f41c400323', 'profile_sha256': '8f1e6aa83db877ab36e05806086c5070bf2f23830f782f7119a1498325bb51d9', 'backend_sha256': 'bfd6dda9f576ed2d625cb3549b077f7b49a01f60b1537fe2f668d7dbaa51ce7f', 'catalog_sha256': '1adaffe6b17e033ed244ac534b2ba90c4fd824e22d964191795ecededc97bb97', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RESULTS_WORKSPACE_GUIDES = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '24f46bc95e47b6ba9a98de726f16ab73bc4c72f1f089ffc41c167e4b708052ac', 'profile_sha256': '3dc4dc23ba1f96611387dbf1926278843e62be3171803547c247d90842b47ce9', 'backend_sha256': '3532bdc40396fb78a298430f09ef0a569505f4504aa55e118e558e5e2aee5cac', 'catalog_sha256': '71d9c199b4a69a0313bf194dfe65ad2a2cce4a9e972c6f4d3998c364daa57d04', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_NAMED_MODEL_ENDPOINTS = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'c70e5f5f67151e06bda0871c06652d488f96e4f19d37d66609804e88dc250df8', 'profile_sha256': 'f562122fff919cbb300725e4176519ab194249ca6056d573bfd8a7856cbafbf2', 'backend_sha256': '548bd8a51b244b4d686dcc9b9e7f2c072cce4584e69523ce8d627852e2612aed', 'catalog_sha256': 'f79e657b02aa893b20671ad6ef6f90949b85b536378befa05ddf774ff65f1c9c', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_STUDY = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'ba023bbfc209d7227926ad78e49295e0b862715e0a163307b8bebad235af4ab7', 'profile_sha256': '67371bfcad50236ea23203a7b4f8b759214e2a657cea1ffcb3509d9abae56e8c', 'backend_sha256': 'd1eb140768b53c5ceda826167a521aeaee9a9dda2d8ce20252152399e9d1c197', 'catalog_sha256': '0933e0931d004ee6710abfa14737892a3325e55bfd7d929d22ec0691fa86a784', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FITTED_STUDY_ADOPTION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '9821a0a72c766d5b603a418b6a70800f98cc5f48cfa3b0bd8794545c6c94a602', 'profile_sha256': '56f18a013e5c8bd8b7ebf2ebc43a229d9f7735f9538fee54f2335b4799df01d8', 'backend_sha256': '85f088c214e65407fdbcefc2e4afcf39282a658b1486c719af86494c3f76c70a', 'catalog_sha256': '9561aef52a574804d5e002660e4b7d758f0e6c7773cbc96d7a7993eeea281063', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FITTED_PAIR_INTERSECTIONS = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'b62d1cc3975b12cbb784975239d0e012670f8588fe03279d1035b1f050051356', 'profile_sha256': '32341b7a9a76dbbf280cb99b6214158bede132085e7bc12d36b8534d98763920', 'backend_sha256': '701b861a10ec6b3c4e0e0d69b2f80ff304d513b7e80d1685e098c83beff1cd92', 'catalog_sha256': '16dbf5b5e036819112857cfc3ad8a00611fa1f18cb6fad849869c9c7781008bc', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FITTED_PAIR_CHOOSER = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '2d0d82493fb0481e398e3471d66ee364f050b43043c5494bf8e59d066449b5f1', 'profile_sha256': 'ece291c7508c846a4cb2b50f56b55cd441494f189f4e3c9d76bb68fc7c635b5a', 'backend_sha256': '887c60609549b1e8705b4fbc8e5c44aec55c1ea9fe06962c30d71d454fb41075', 'catalog_sha256': 'ad280b5121866bbb77ee879d33321881b56f0bdfe248c4514d382f72e2f99028', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_INTEGRAL = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'a3489ba0cf1fecb9291138e877676e1218fa698075f0e2124a7984f1a16ac8e2', 'profile_sha256': 'fe5891472e0a161411f7e27e4325361cc93fe59d402007cfcbf0e4de0f0d19bc', 'backend_sha256': '73b3008fc37e0d20408d7b1fe48a7c11af51df4dddf6141677c23e1fa1e9fd43', 'catalog_sha256': 'cc608e0ecc282ac67f36a8faf7682a38092af8ddd82ee481736dd7328618d80f', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_JOB_SETTINGS_READ = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'ed8b45cd61fc01daae438eb46c971920421857f2f38b31392a05babe550247e2', 'profile_sha256': 'f838e141e8fec51accc122fc66b61a914b0c22010e317a31a2a95ba682393d12', 'backend_sha256': '1c5a62199340191ff7c2ad62d6b1e3c42cd028633c16dd00612eee5c81c7a301', 'catalog_sha256': '049b6358dde9add869f3086cb4dbab1cc36819ae1edf511d62a61a25ecfc986e', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RETAINED_FIT_SNAPSHOT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '87900efc0bfaa0f238b4c3dc4e11c3e303af10d26d70bf1ff28ab071beaa6d19', 'profile_sha256': '7de9cd7b056eca7e15069b803741108dc454c5a02d39002307e1ee8d265edb67', 'backend_sha256': 'f4010c23648aff29359ae954a1e425a8c10c3ab295aaa63d1ab7c50a4bebbe37', 'catalog_sha256': 'bb4179010c20a4697d64309d8c28a1fbc71c6c6605c63b2eb345a2cc05321605', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PIECEWISE_ADDITION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'a7ee307c18f1f174302781e27f04836c8144949edd4bc75ca80eeafec1502ca9', 'profile_sha256': 'acd5d43a7ed5adbba0b59ca5545c9ecf478627c6ce2b23a0ea453e3b03bfd480', 'backend_sha256': '20b65ec1550053e76b91c6a1ac4c5c954281b9cc54b69c2792f2dd0843cc7e82', 'catalog_sha256': '4975fddfa509cec796901a1dff87c7d7706552fad586521f160d49b987ae20ee', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_SCALE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '24a4b44871a735d89832b6f49bd7eba5d3831dfc0ea1d478abdda58fecd6ebd0', 'profile_sha256': '9aebcf542591deccf44e996f2696f8d8cc0eb8524f23851644126b28438d289b', 'backend_sha256': '1d18bdab7e74377eead1598db4c7d1e4b85947906c2bb867c60f905b4d50d423', 'catalog_sha256': '80593f503413bcae5d68a35cbd8ba19c5412178e1ac427bf79cdba9b0d57ba55', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_DIAGNOSTIC = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'f762c55548dc4f766aa92143c2709a77e0fb97d68cb82ec094eea4156d110ea8', 'profile_sha256': 'f94083024fd1489515737f56612c21065c9f7b0959566d3116f571f46d20759b', 'backend_sha256': '033e7803aefbf36e626ed65230f6ec4d1f94b724d15c0198028d20bb11ed53c7', 'catalog_sha256': '27d68b1cf249a7d49d425697a74122c4c4b6dd75fcf7db7556eddbc59fd506ae', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PIECEWISE_RESOURCE_STATUS = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '9594d65fec1a2b98216f29235f62aeac4b25e067bc51249fd34214c72645f099', 'profile_sha256': '5c904162e857c742a0d5d4b6654bc063d8852de1da6db1324c7598abc79d2050', 'backend_sha256': '00db52c32062f5a27148e0e29949fa52913ef9946dbecb2dcf92009b583c4050', 'catalog_sha256': '27c36b0dc7d86f2f081d5dbf00a84142632fe308541bd041015ceabb88672764', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_ARTICLE_OPERAND_PROTECTED = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '309e64c202dca8e69dd4fab40df92c5cd0d1288e5fe497b14eaea64b822e93c6', 'profile_sha256': '4606a7b0d2a6c1903b1f5483c87dec80c7b8184f774f205c1343e617653d6ee9', 'backend_sha256': '3518d292a3d34d3a87e30ffcd6ab36114fe17e77c291c8576f20c30df18fa66d', 'catalog_sha256': '833d3f6be0baade4225c0fee0d58d28ede6d52685c528234097d8e5315ca3f83', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_FUNCTION_COPY_CATALOG_BOUND = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'ea60551cb5313aebbaf2c883684f2fc3167ba8888b8cee1671d3ff3a6cf11b33', 'profile_sha256': 'fc947edcf8fdb9b741186396453180b5f72945f98958be938fa861ef92aa9f28', 'backend_sha256': '771b39e4ca87b86cf8d08aec07069c6189da2e4d7fe8c7adce54b2633af1a07b', 'catalog_sha256': '7d7b45251289eb091708eb23f400b64442e3d4c92a6572ec17f0a83a046bd9c0', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RELEASE_SCRIPT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '70cd71521eef65d336da00edeb7bc5b1701c1362344e880a22a8f5e702415819', 'profile_sha256': 'f92d7149274fca42de5ee1b4a4c6a53119855518dad3037f51bb81ff64eabdda', 'backend_sha256': '5d47820e8a727661f1d7c88a02f7d7d97e6061ed2585cf361e28901ba00465b2', 'catalog_sha256': '62aa6f82e72a4ab832f1b8736f908668b946ba057213b69653f669c79a69cec1', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RETAINED_FITTER_PCHIP = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '78a895ae00ef4156b170b3fecdbb4759b4af00c9d45629752627cce1144fd4db', 'profile_sha256': '6e62c5031cb27f79fa45c973bfc2b8382d5c9db8a022ff7b0a0c0d57cfd1e05f', 'backend_sha256': '9a3d620cf83ae51aa01227a8cfaec0835c515e4e1e823721bf94f58596fd7336', 'catalog_sha256': '7216ea74241f35944f4a043e6de412f043416501850c6faf5c8951143d1d1edc', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RETAINED_FITTER_PAIR_EXTREMA = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '595f758cfc4352fa6465be8735026aa47cc31cb890c09403c06b9d1f72523470', 'profile_sha256': '0358842543f9d2c959f7345d23cea7ea8d792c9ef6476cc1726bcb09c29a2b77', 'backend_sha256': '95a5e26b7d1979988dbdd71c48fbcd07dafc9a08ae212249454ba4ec7714ac80', 'catalog_sha256': '38792ebd85beef65af25960c36637f8a5449798d7219cdb25b8efc2807688c81', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_EXTREMA_RUNTIME = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '85580c73ab29aa7709fe768abac6fe56eaa2918cffd4db3afe762f4e1749f346', 'profile_sha256': '10a72d86853827b3a897874057f167c894b16d95a88e64c8c9cae858f9004a6c', 'backend_sha256': 'ac0e1dc0821d92966362442cd3d937bef2ba3331e1f1c4a5db89731f55da5c73', 'catalog_sha256': '64f67e20ef3f71104e7cb7eadb4c0bae3ece87d5cc7f4607766536d11c82eb6d', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_EXTREMA_LIFETIME_GRAPH = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'd1496bef028ac2f69e63e48cced633c77292132be76f983d28ccf7786199c350', 'profile_sha256': '3c68c3413624ecfe67683000531492c9a6935e1d41690c1fa73279d3a3846222', 'backend_sha256': '5ee425e1e148c95cc4cae93bb95d59b56a545220f5906b3765616515a3125f0e', 'catalog_sha256': '5a25a78b159aae612f6d9f2df91fc192b039079ad14273409e580aa2aa0942d7', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_EXTREMA_SINGLE_ADMISSION = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '405f50f826b5b344001dcf16e5c8cb31e5b88bd2851b912827a979c88fa1c812', 'profile_sha256': 'ea76ecb69cef9d911cd7b0cb215627612605d49d50ccac2f4a15dca5421547b9', 'backend_sha256': 'd01187b3b0cff2af9f6e27630644260148334148e6b182362294dce3f4426777', 'catalog_sha256': '7e9a8dbf0456386011bd6b1149f2b860742592a300307a26f6a34eb8f48f8e9c', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RAM_V2 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '4c04054527762667aac228ed8bf9b882930bf1ae05a51a40aee3790601049265', 'profile_sha256': '76e82e1385eb47ad6baf58b92543cfb8026590cc2d39c2bdbf0632d2dfc84e65', 'backend_sha256': 'de307d35788d132ec1ca5dd82cf7879344dce1754df6855e6dc81a006d4dd26f', 'catalog_sha256': '016c2233ea26f6f39c95899704e60dc039b1619c9ed01e4778c45028f897b393', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RESOURCE_JOB_LOCK = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '6577dce5ed3ef2d2a14174f6d473baebfe0d332401b1037ad91787ffa6527a8a', 'profile_sha256': '2d0e1402ade0ee9ef7ef9b56ea8f4a00c2e5a48efe59f8e0f417056b268169a0', 'backend_sha256': '28a2c29fe75a2f02af8846bf646abccd25ef67e6bc82180a46dc2e1952d60ba6', 'catalog_sha256': '1f2b25171133a9feb664df887d645d68019971130edd4441f6a6f63fbd22fe80', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_QUANTITY_EXP_STALE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'eba07a1db64cbc4db288d15272f049a3ed166686459d06a27943e2e436e0efa0', 'profile_sha256': 'ac159dc678eca9f9d76a16615a5054af4aced1b562c8fb6b9469d0bb3bb3b1be', 'backend_sha256': 'c656e8bdbd5971c2aad5a54e26beb2185b8f428d606e263f05c7296cf7287312', 'catalog_sha256': '8d3fb4ab0f70a906734f2905fcbe3ad175cdc60dcb9213bfc49386ab3c82c5a5', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_RELEASE012_GUARD = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'd986e4b085aec1dbb6a1722aeba36eb870230a419a7851c95ce7338c41336232', 'profile_sha256': '4dea6cc867e5dcd1c12c00d6d502629f9fe4a89696ec0eea546b341e22800bc0', 'backend_sha256': '53a2d23884bae61e4a68e427be8917151237cf6228d7a3e05bdeb220fe6e63d4', 'catalog_sha256': 'fcfe3265637b5e35c08611f03143c097515985263cb8dcaa7f5866a9254a733d', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_WORKSPACE_CURVE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '9c28744ccb159a68345e0542145cb4211bd524f40ff830d2454b21a54ed9fc68', 'profile_sha256': '43de3419ba5ca4f832fe877392546a1f078c298a24e9543fcb81fb7b60d6191d', 'backend_sha256': 'c786335504aa331e73bc737a210bd98c151d7e2ca56e816e8dfebfe5989360f6', 'catalog_sha256': '7f9d5633bb1d3e4b5dbc2245ec8a328e16868567587a31e1e20bdf48f914cdd9', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_CURVE_CANCEL_GUIDE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '6f6e52dbcf32716031a2ac916f9bcdc734ffb7f983b11aa8dc4734471df673ff', 'profile_sha256': '00308dbedebf7079a60a8d006ed7c5d4906fea809487b9fcbed34752e2d9cccf', 'backend_sha256': 'f86fa140a07964bd685dd8f8674f4c776bbed7bf00e599aaeb76e33d016577bb', 'catalog_sha256': '89ca532800ec6eb5ec8b6a4752ddc54f8fb4f346b83b38d8e5ff7f4c88ed6073', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_MANUALS_98E7 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': 'be5b3b3c0471aa2d1f84acf9a7266c0432e5a09bb4e8fd9c2402a1f8c5e64f60', 'profile_sha256': 'bf2c5b8d44827a3f64ce3de0401778036f13b6f887ab21afc70c29adaa2fc071', 'backend_sha256': '4d948d0f89de2cc122c1895efb84162ada9f4b31f7a19a01e2a4c93f5769e990', 'catalog_sha256': 'ab831db9580b9b185a02aecb5690197d4224edaf4f28027132a556b8c9e7164f', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_GENERATOR_PLOT = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '2c5e36a5da1e29e635d32748034bb836372b004b5ad18267bc6b1ca67fda2c53', 'profile_sha256': '47bba44ee3dbec88e15aab2feff0a207d64bb122f4217e317771185966db9103', 'backend_sha256': '8559b95a2478964ce60ffec4623157a2241ee06a1b449e255571a03f1611f942', 'catalog_sha256': '4a29a4bafe3e3d6c8754c9f611bc9e4c108372815b75f08bdfcb0665faa22ced', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_PLOT_API_INFO = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '9815bfb1246a4fbeb0f2c0b5f04925e88fef305ba8439c9675f7453b5c6a0558', 'profile_sha256': 'b1f7b943cd692db5871c2a3487eec68237b40110c2b3b256fca0c24d8e43cb69', 'backend_sha256': '1197cc7c97c47e80c707db539f9f11b733f60f744ef2336961ff8e2d502914de', 'catalog_sha256': 'fb3b0012ec6b1359be6c1a6a97f4fd983561da44d4d3a958ca63d7ed7f8ccdbb', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_STORED_FIT_SHAPE = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '32e079ff80c88df590a6ed3f312c7cbec98e8c1c8fee1c313afe32aea10e09f9', 'profile_sha256': '907dd8610ddb0470e2ab39768ae28acb3a17ad5cb58ef210be6810152a75097b', 'backend_sha256': 'fd3a1dc4e5c11fd7aac808af5b38d5ea25faa8dd00de1ba9f004d511458ef153', 'catalog_sha256': 'f0fc74c18bcf3ea2d3f03407d4e21b572cb65486ca1e141dafa890084c470e54', 'compatibility': 'same-scientific-sources.v1'}


_FORMAL_CHART_PRIOR_EDITORIAL_95C8 = {'provider_id': 'thyratron.ge_2d21_formal_v1', 'manifest_sha256': '27792aaf2813c6532530f7300c9ba1a00c9f43a7c36033ff586b0672112e7fe8', 'profile_sha256': '117ec6dc958d619a3220794f2955cdd271071cc71f2a4373800c0d05e4afae47', 'backend_sha256': 'b7f48c42ccd854f9399a0df88c1864b0a35b995761958429d00fdfab1686a7d3', 'catalog_sha256': 'ba9afdf82ace07746f961dc2add6a2b2d102c46a172df0ca6a2e72f84a1100a3', 'compatibility': 'same-scientific-sources.v1'}


def _select_original_formal_chart(captured, reference, catalog, current_manifest, current_profile,
                                  current_backend, read_framework):
    if reference not in (_FORMAL_CHART_COMPONENT, _FORMAL_CHART_PRIOR_CANVAS, _FORMAL_CHART_PRIOR_CREATION, _FORMAL_CHART_PRIOR_VIEWER_LATEX_COPY, _FORMAL_CHART_PRIOR_WORKSPACE_TRANSITION, _FORMAL_CHART_PRIOR_JOB05_EXECUTION, _FORMAL_CHART_PRIOR_RETAINED_SCHEMA, _FORMAL_CHART_PRIOR_OPERAND_REVISION, _FORMAL_CHART_PRIOR_PUBLICATION_GUIDE, _FORMAL_CHART_PRIOR_RETAINED_GRAPH, _FORMAL_CHART_PRIOR_READINESS, _FORMAL_CHART_PRIOR_BROWSER_SCIENTIFIC_READ, _FORMAL_CHART_PRIOR_DATASET_READ_BUDGET, _FORMAL_CHART_PRIOR_GROUP_ROW_DRAG, _FORMAL_CHART_PRIOR_TABLE_PAGES_ON_GROUP_CLICK, _FORMAL_CHART_PRIOR_STRUCTURAL_WORKER_OS_MEMORY, _FORMAL_CHART_PRIOR_DISK_CACHE_UNLIMITED_DEFAULTS, _FORMAL_CHART_PRIOR_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE, _FORMAL_CHART_PRIOR_GROUP_READ_MOVE_AFTER_PREVIEW, _FORMAL_CHART_PRIOR_SCIENTIFIC_READ_RESOURCE_LOADER, _FORMAL_CHART_PRIOR_ADVISORY_CLOSE_FOREGROUND, _FORMAL_CHART_PRIOR_ORDERED_PLACEMENT_DAAA, _FORMAL_CHART_PRIOR_SESSION_INSPECTION_PAYLOAD_SINGLE_READ, _FORMAL_CHART_PRIOR_CANCELLED_PREVIEW_BRIDGE, _FORMAL_CHART_PRIOR_STORED_FOURIER_GRAPH_CURRENT, _FORMAL_CHART_PRIOR_MATH_CALCULATION_CLOSE, _FORMAL_CHART_PRIOR_MATH_WORKSPACE_DIRTY, _FORMAL_CHART_PRIOR_ADOPTED_PREVIEW_RECEIPT, _FORMAL_CHART_PRIOR_VIEWER_CATALOG_ICON_D0DF, _FORMAL_CHART_PRIOR_CATALOG_SAME_BUFFER_7B, _FORMAL_CHART_PRIOR_SPECTROSCOPY_OWNER_137_141_144_07C, _FORMAL_CHART_PRIOR_CSV_SINGLE_ACQUISITION_D54, _FORMAL_CHART_PRIOR_FOREGROUND_WATCH_CAD_EAB, _FORMAL_CHART_PRIOR_FOURIER_ALGEBRA_OBSERVATION_ACF, _FORMAL_CHART_PRIOR_BRIDGE_CATALOG_RETIREMENT, _FORMAL_CHART_PRIOR_FOURIER_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_NATIVE2D_STAR_MARKER, _FORMAL_CHART_PRIOR_RLC_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_CURVEFIT_ACCEPTED_HISTORY_RLC, _FORMAL_CHART_PRIOR_CURVEFIT_LEGEND_SAVE_GUARD, _FORMAL_CHART_PRIOR_STUDY_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_FUNCTION_BROWSER_RECONCILIATION63, _FORMAL_CHART_PRIOR_FUNCTION_BROWSER_SESSION_CHOICE_CA4, _FORMAL_CHART_PRIOR_METADATA_OPENING_STATUS_C86, _FORMAL_CHART_PRIOR_DATASET_PACKET02_30FB, _FORMAL_CHART_PRIOR_NAMESPACE_CSV_SESSION85E, _FORMAL_CHART_PRIOR_PROJECT_SESSION_GUARDIAN1793, _FORMAL_CHART_PRIOR_PREVIEW_RELEASE_EAEF, _FORMAL_CHART_PRIOR_MODULE_INVENTORY_F481, _FORMAL_CHART_PRIOR_SCALAR_AST_SUBTRACTION, _FORMAL_CHART_PRIOR_WORKSPACE_WRITE_RECOVERY6386, _FORMAL_CHART_PRIOR_EXPRESSION_SOURCE_CUSTODY, _FORMAL_CHART_PRIOR_PREVIEW_SERIAL_F5DD, _FORMAL_CHART_PRIOR_SCALAR_GUARDED_OPERATIONS, _FORMAL_CHART_PRIOR_NATIVE3D_TRUSTED_OS_MEMORY, _FORMAL_CHART_PRIOR_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW, _FORMAL_CHART_PRIOR_MATH_GRAPH_PICK_VIEWPORT, _FORMAL_CHART_PRIOR_FINITE_TERM_SELECTION, _FORMAL_CHART_PRIOR_ALGEBRA_OPERAND_HISTORY, _FORMAL_CHART_PRIOR_CUMULATIVE_M17_M22, _FORMAL_CHART_PRIOR_M22_NATIVE_SAMPLE, _FORMAL_CHART_PRIOR_M22_LIFETIME, _FORMAL_CHART_PRIOR_WORKSPACE_CHOOSER, _FORMAL_CHART_PRIOR_RESULTS_WORKSPACE_GUIDES, _FORMAL_CHART_PRIOR_NAMED_MODEL_ENDPOINTS, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_STUDY, _FORMAL_CHART_PRIOR_FITTED_STUDY_ADOPTION, _FORMAL_CHART_PRIOR_FITTED_PAIR_INTERSECTIONS, _FORMAL_CHART_PRIOR_FITTED_PAIR_CHOOSER, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_INTEGRAL, _FORMAL_CHART_PRIOR_JOB_SETTINGS_READ, _FORMAL_CHART_PRIOR_RETAINED_FIT_SNAPSHOT, _FORMAL_CHART_PRIOR_PIECEWISE_ADDITION, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_SCALE, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_DIAGNOSTIC, _FORMAL_CHART_PRIOR_PIECEWISE_RESOURCE_STATUS, _FORMAL_CHART_PRIOR_ARTICLE_OPERAND_PROTECTED, _FORMAL_CHART_PRIOR_FUNCTION_COPY_CATALOG_BOUND, _FORMAL_CHART_PRIOR_RELEASE_SCRIPT, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PCHIP, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PAIR_EXTREMA, _FORMAL_CHART_PRIOR_EXTREMA_RUNTIME, _FORMAL_CHART_PRIOR_EXTREMA_LIFETIME_GRAPH, _FORMAL_CHART_PRIOR_EXTREMA_SINGLE_ADMISSION, _FORMAL_CHART_PRIOR_RAM_V2, _FORMAL_CHART_PRIOR_RESOURCE_JOB_LOCK, _FORMAL_CHART_PRIOR_QUANTITY_EXP_STALE, _FORMAL_CHART_PRIOR_RELEASE012_GUARD, _FORMAL_CHART_PRIOR_WORKSPACE_CURVE, _FORMAL_CHART_PRIOR_CURVE_CANCEL_GUIDE, _FORMAL_CHART_PRIOR_MANUALS_98E7, _FORMAL_CHART_PRIOR_GENERATOR_PLOT, _FORMAL_CHART_PRIOR_PLOT_API_INFO, _FORMAL_CHART_PRIOR_STORED_FIT_SHAPE, _FORMAL_CHART_PRIOR_EDITORIAL_95C8):
        fail('The formal chart requires the exact reviewed original component archive')
    old_profile = deepcopy(captured['profile'])
    old_manifest = deepcopy(captured['provider'])
    old_catalog = dict(captured['catalog'])
    old_rows = old_catalog['schemas']
    old_ops = old_catalog['operators']
    chart_id = 'urn:gxtxt:mathematics:formal-chart-family-operator:v1'
    recipe_id = 'urn:gxtxt:mathematics:formal-chart-recipe:v1'
    original_pair = old_rows[-2:]
    if reference in (_FORMAL_CHART_PRIOR_ALGEBRA_OPERAND_HISTORY, _FORMAL_CHART_PRIOR_CUMULATIVE_M17_M22, _FORMAL_CHART_PRIOR_M22_NATIVE_SAMPLE, _FORMAL_CHART_PRIOR_M22_LIFETIME, _FORMAL_CHART_PRIOR_WORKSPACE_CHOOSER, _FORMAL_CHART_PRIOR_RESULTS_WORKSPACE_GUIDES, _FORMAL_CHART_PRIOR_NAMED_MODEL_ENDPOINTS, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_STUDY, _FORMAL_CHART_PRIOR_FITTED_STUDY_ADOPTION, _FORMAL_CHART_PRIOR_FITTED_PAIR_INTERSECTIONS, _FORMAL_CHART_PRIOR_FITTED_PAIR_CHOOSER, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_INTEGRAL, _FORMAL_CHART_PRIOR_JOB_SETTINGS_READ, _FORMAL_CHART_PRIOR_RETAINED_FIT_SNAPSHOT, _FORMAL_CHART_PRIOR_PIECEWISE_ADDITION, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_SCALE, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_DIAGNOSTIC, _FORMAL_CHART_PRIOR_PIECEWISE_RESOURCE_STATUS, _FORMAL_CHART_PRIOR_ARTICLE_OPERAND_PROTECTED, _FORMAL_CHART_PRIOR_FUNCTION_COPY_CATALOG_BOUND, _FORMAL_CHART_PRIOR_RELEASE_SCRIPT, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PCHIP, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PAIR_EXTREMA, _FORMAL_CHART_PRIOR_EXTREMA_RUNTIME, _FORMAL_CHART_PRIOR_EXTREMA_LIFETIME_GRAPH, _FORMAL_CHART_PRIOR_EXTREMA_SINGLE_ADMISSION, _FORMAL_CHART_PRIOR_RAM_V2, _FORMAL_CHART_PRIOR_RESOURCE_JOB_LOCK, _FORMAL_CHART_PRIOR_QUANTITY_EXP_STALE, _FORMAL_CHART_PRIOR_RELEASE012_GUARD, _FORMAL_CHART_PRIOR_WORKSPACE_CURVE, _FORMAL_CHART_PRIOR_CURVE_CANCEL_GUIDE, _FORMAL_CHART_PRIOR_MANUALS_98E7, _FORMAL_CHART_PRIOR_GENERATOR_PLOT, _FORMAL_CHART_PRIOR_PLOT_API_INFO, _FORMAL_CHART_PRIOR_STORED_FIT_SHAPE, _FORMAL_CHART_PRIOR_EDITORIAL_95C8):
        original_pair = [row for row in old_rows if row['schema_id'] in (recipe_id, chart_id)]
    original_operator = [row for row in old_ops if row['schema_id'] == chart_id]
    profile_ref = dict(provider_id=_FORMAL_CHART_PROVIDER,
                       path='plugins/models/'+_FORMAL_CHART_PROVIDER+'/profile.json',
                       sha256=reference['profile_sha256'])
    if ([row['schema_id'] for row in original_pair] != [recipe_id, chart_id]
            or [row for row in catalog['schemas'] if row['schema_id'] in (recipe_id, chart_id)] != original_pair
            or original_operator != [row for row in catalog['operators'] if row['schema_id'] == chart_id]
            or [row for row in old_catalog['function_profiles'] if row['provider_id'] == _FORMAL_CHART_PROVIDER] != [profile_ref]):
        fail('The original formal chart schemas or operator differ from the reviewed component')
    if reference in (_FORMAL_CHART_PRIOR_CANVAS, _FORMAL_CHART_PRIOR_CREATION, _FORMAL_CHART_PRIOR_VIEWER_LATEX_COPY, _FORMAL_CHART_PRIOR_WORKSPACE_TRANSITION, _FORMAL_CHART_PRIOR_JOB05_EXECUTION, _FORMAL_CHART_PRIOR_RETAINED_SCHEMA, _FORMAL_CHART_PRIOR_OPERAND_REVISION, _FORMAL_CHART_PRIOR_PUBLICATION_GUIDE, _FORMAL_CHART_PRIOR_RETAINED_GRAPH, _FORMAL_CHART_PRIOR_READINESS, _FORMAL_CHART_PRIOR_BROWSER_SCIENTIFIC_READ, _FORMAL_CHART_PRIOR_DATASET_READ_BUDGET, _FORMAL_CHART_PRIOR_GROUP_ROW_DRAG, _FORMAL_CHART_PRIOR_TABLE_PAGES_ON_GROUP_CLICK, _FORMAL_CHART_PRIOR_STRUCTURAL_WORKER_OS_MEMORY, _FORMAL_CHART_PRIOR_DISK_CACHE_UNLIMITED_DEFAULTS, _FORMAL_CHART_PRIOR_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE, _FORMAL_CHART_PRIOR_GROUP_READ_MOVE_AFTER_PREVIEW, _FORMAL_CHART_PRIOR_SCIENTIFIC_READ_RESOURCE_LOADER, _FORMAL_CHART_PRIOR_ADVISORY_CLOSE_FOREGROUND, _FORMAL_CHART_PRIOR_ORDERED_PLACEMENT_DAAA, _FORMAL_CHART_PRIOR_SESSION_INSPECTION_PAYLOAD_SINGLE_READ, _FORMAL_CHART_PRIOR_CANCELLED_PREVIEW_BRIDGE, _FORMAL_CHART_PRIOR_STORED_FOURIER_GRAPH_CURRENT, _FORMAL_CHART_PRIOR_MATH_CALCULATION_CLOSE, _FORMAL_CHART_PRIOR_MATH_WORKSPACE_DIRTY, _FORMAL_CHART_PRIOR_ADOPTED_PREVIEW_RECEIPT, _FORMAL_CHART_PRIOR_VIEWER_CATALOG_ICON_D0DF, _FORMAL_CHART_PRIOR_CATALOG_SAME_BUFFER_7B, _FORMAL_CHART_PRIOR_SPECTROSCOPY_OWNER_137_141_144_07C, _FORMAL_CHART_PRIOR_CSV_SINGLE_ACQUISITION_D54, _FORMAL_CHART_PRIOR_FOREGROUND_WATCH_CAD_EAB, _FORMAL_CHART_PRIOR_FOURIER_ALGEBRA_OBSERVATION_ACF, _FORMAL_CHART_PRIOR_BRIDGE_CATALOG_RETIREMENT, _FORMAL_CHART_PRIOR_FOURIER_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_NATIVE2D_STAR_MARKER, _FORMAL_CHART_PRIOR_RLC_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_CURVEFIT_ACCEPTED_HISTORY_RLC, _FORMAL_CHART_PRIOR_CURVEFIT_LEGEND_SAVE_GUARD, _FORMAL_CHART_PRIOR_STUDY_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_FUNCTION_BROWSER_RECONCILIATION63, _FORMAL_CHART_PRIOR_FUNCTION_BROWSER_SESSION_CHOICE_CA4, _FORMAL_CHART_PRIOR_METADATA_OPENING_STATUS_C86, _FORMAL_CHART_PRIOR_DATASET_PACKET02_30FB, _FORMAL_CHART_PRIOR_NAMESPACE_CSV_SESSION85E, _FORMAL_CHART_PRIOR_PROJECT_SESSION_GUARDIAN1793, _FORMAL_CHART_PRIOR_PREVIEW_RELEASE_EAEF, _FORMAL_CHART_PRIOR_MODULE_INVENTORY_F481, _FORMAL_CHART_PRIOR_SCALAR_AST_SUBTRACTION, _FORMAL_CHART_PRIOR_WORKSPACE_WRITE_RECOVERY6386, _FORMAL_CHART_PRIOR_EXPRESSION_SOURCE_CUSTODY, _FORMAL_CHART_PRIOR_PREVIEW_SERIAL_F5DD, _FORMAL_CHART_PRIOR_SCALAR_GUARDED_OPERATIONS, _FORMAL_CHART_PRIOR_NATIVE3D_TRUSTED_OS_MEMORY, _FORMAL_CHART_PRIOR_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW, _FORMAL_CHART_PRIOR_MATH_GRAPH_PICK_VIEWPORT, _FORMAL_CHART_PRIOR_FINITE_TERM_SELECTION, _FORMAL_CHART_PRIOR_ALGEBRA_OPERAND_HISTORY, _FORMAL_CHART_PRIOR_CUMULATIVE_M17_M22, _FORMAL_CHART_PRIOR_M22_NATIVE_SAMPLE, _FORMAL_CHART_PRIOR_M22_LIFETIME, _FORMAL_CHART_PRIOR_WORKSPACE_CHOOSER, _FORMAL_CHART_PRIOR_RESULTS_WORKSPACE_GUIDES, _FORMAL_CHART_PRIOR_NAMED_MODEL_ENDPOINTS, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_STUDY, _FORMAL_CHART_PRIOR_FITTED_STUDY_ADOPTION, _FORMAL_CHART_PRIOR_FITTED_PAIR_INTERSECTIONS, _FORMAL_CHART_PRIOR_FITTED_PAIR_CHOOSER, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_INTEGRAL, _FORMAL_CHART_PRIOR_JOB_SETTINGS_READ, _FORMAL_CHART_PRIOR_RETAINED_FIT_SNAPSHOT, _FORMAL_CHART_PRIOR_PIECEWISE_ADDITION, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_SCALE, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_DIAGNOSTIC, _FORMAL_CHART_PRIOR_PIECEWISE_RESOURCE_STATUS, _FORMAL_CHART_PRIOR_ARTICLE_OPERAND_PROTECTED, _FORMAL_CHART_PRIOR_FUNCTION_COPY_CATALOG_BOUND, _FORMAL_CHART_PRIOR_RELEASE_SCRIPT, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PCHIP, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PAIR_EXTREMA, _FORMAL_CHART_PRIOR_EXTREMA_RUNTIME, _FORMAL_CHART_PRIOR_EXTREMA_LIFETIME_GRAPH, _FORMAL_CHART_PRIOR_EXTREMA_SINGLE_ADMISSION, _FORMAL_CHART_PRIOR_RAM_V2, _FORMAL_CHART_PRIOR_RESOURCE_JOB_LOCK, _FORMAL_CHART_PRIOR_QUANTITY_EXP_STALE, _FORMAL_CHART_PRIOR_RELEASE012_GUARD, _FORMAL_CHART_PRIOR_WORKSPACE_CURVE, _FORMAL_CHART_PRIOR_CURVE_CANCEL_GUIDE, _FORMAL_CHART_PRIOR_MANUALS_98E7, _FORMAL_CHART_PRIOR_GENERATOR_PLOT, _FORMAL_CHART_PRIOR_PLOT_API_INFO, _FORMAL_CHART_PRIOR_STORED_FIT_SHAPE, _FORMAL_CHART_PRIOR_EDITORIAL_95C8):
        _check_catalog(old_catalog, catalog, read_framework)
        check_release_closure(captured['backend'], current_backend, reference['catalog_sha256'],
                              read_framework, host=True)
    else:
        _check_catalog(dict(old_catalog, schemas=old_rows[:-2], operators=old_ops[:-1]), catalog, read_framework)
    previous_backend = old_profile['backend_manifest']
    next_backend = current_profile['backend_manifest']
    original_dependency, = old_manifest['pinned_dependencies']
    if (previous_backend['path'] != next_backend['path']
            or previous_backend['sha256'] != reference['backend_sha256']
            or original_dependency['reference']['content_sha256'] != previous_backend['sha256']):
        fail('The original formal chart differs from its checked Host reference')
    old_profile['backend_manifest'] = next_backend
    original_dependency['reference']['content_sha256'] = next_backend['sha256']
    if old_profile != current_profile or old_manifest != current_manifest:
        fail('The original formal chart changes its declared source, permissions or serializer')
    old_backend = captured['backend']
    if (set(old_backend) != set(current_backend) or
            any(old_backend[key] != current_backend[key] for key in old_backend if key != 'framework_files')):
        fail('The formal chart Host changes its exact registered runtime requirements')
    for name, (previous, current) in _FORMAL_CHART_FILES.items():
        if reference in (_FORMAL_CHART_PRIOR_CANVAS, _FORMAL_CHART_PRIOR_CREATION, _FORMAL_CHART_PRIOR_VIEWER_LATEX_COPY, _FORMAL_CHART_PRIOR_WORKSPACE_TRANSITION, _FORMAL_CHART_PRIOR_JOB05_EXECUTION, _FORMAL_CHART_PRIOR_RETAINED_SCHEMA, _FORMAL_CHART_PRIOR_OPERAND_REVISION, _FORMAL_CHART_PRIOR_PUBLICATION_GUIDE, _FORMAL_CHART_PRIOR_RETAINED_GRAPH, _FORMAL_CHART_PRIOR_READINESS, _FORMAL_CHART_PRIOR_BROWSER_SCIENTIFIC_READ, _FORMAL_CHART_PRIOR_DATASET_READ_BUDGET, _FORMAL_CHART_PRIOR_GROUP_ROW_DRAG, _FORMAL_CHART_PRIOR_TABLE_PAGES_ON_GROUP_CLICK, _FORMAL_CHART_PRIOR_STRUCTURAL_WORKER_OS_MEMORY, _FORMAL_CHART_PRIOR_DISK_CACHE_UNLIMITED_DEFAULTS, _FORMAL_CHART_PRIOR_PREVIEW_PREFLIGHT_AFTER_DISK_CACHE, _FORMAL_CHART_PRIOR_GROUP_READ_MOVE_AFTER_PREVIEW, _FORMAL_CHART_PRIOR_SCIENTIFIC_READ_RESOURCE_LOADER, _FORMAL_CHART_PRIOR_ADVISORY_CLOSE_FOREGROUND, _FORMAL_CHART_PRIOR_ORDERED_PLACEMENT_DAAA, _FORMAL_CHART_PRIOR_SESSION_INSPECTION_PAYLOAD_SINGLE_READ, _FORMAL_CHART_PRIOR_CANCELLED_PREVIEW_BRIDGE, _FORMAL_CHART_PRIOR_STORED_FOURIER_GRAPH_CURRENT, _FORMAL_CHART_PRIOR_MATH_CALCULATION_CLOSE, _FORMAL_CHART_PRIOR_MATH_WORKSPACE_DIRTY, _FORMAL_CHART_PRIOR_ADOPTED_PREVIEW_RECEIPT, _FORMAL_CHART_PRIOR_VIEWER_CATALOG_ICON_D0DF, _FORMAL_CHART_PRIOR_CATALOG_SAME_BUFFER_7B, _FORMAL_CHART_PRIOR_SPECTROSCOPY_OWNER_137_141_144_07C, _FORMAL_CHART_PRIOR_CSV_SINGLE_ACQUISITION_D54, _FORMAL_CHART_PRIOR_FOREGROUND_WATCH_CAD_EAB, _FORMAL_CHART_PRIOR_FOURIER_ALGEBRA_OBSERVATION_ACF, _FORMAL_CHART_PRIOR_BRIDGE_CATALOG_RETIREMENT, _FORMAL_CHART_PRIOR_FOURIER_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_NATIVE2D_STAR_MARKER, _FORMAL_CHART_PRIOR_RLC_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_CURVEFIT_ACCEPTED_HISTORY_RLC, _FORMAL_CHART_PRIOR_CURVEFIT_LEGEND_SAVE_GUARD, _FORMAL_CHART_PRIOR_STUDY_ILLUSTRATED_HELP, _FORMAL_CHART_PRIOR_FUNCTION_BROWSER_RECONCILIATION63, _FORMAL_CHART_PRIOR_FUNCTION_BROWSER_SESSION_CHOICE_CA4, _FORMAL_CHART_PRIOR_METADATA_OPENING_STATUS_C86, _FORMAL_CHART_PRIOR_DATASET_PACKET02_30FB, _FORMAL_CHART_PRIOR_NAMESPACE_CSV_SESSION85E, _FORMAL_CHART_PRIOR_PROJECT_SESSION_GUARDIAN1793, _FORMAL_CHART_PRIOR_PREVIEW_RELEASE_EAEF, _FORMAL_CHART_PRIOR_MODULE_INVENTORY_F481, _FORMAL_CHART_PRIOR_SCALAR_AST_SUBTRACTION, _FORMAL_CHART_PRIOR_WORKSPACE_WRITE_RECOVERY6386, _FORMAL_CHART_PRIOR_EXPRESSION_SOURCE_CUSTODY, _FORMAL_CHART_PRIOR_PREVIEW_SERIAL_F5DD, _FORMAL_CHART_PRIOR_SCALAR_GUARDED_OPERATIONS, _FORMAL_CHART_PRIOR_NATIVE3D_TRUSTED_OS_MEMORY, _FORMAL_CHART_PRIOR_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW, _FORMAL_CHART_PRIOR_MATH_GRAPH_PICK_VIEWPORT, _FORMAL_CHART_PRIOR_FINITE_TERM_SELECTION, _FORMAL_CHART_PRIOR_ALGEBRA_OPERAND_HISTORY, _FORMAL_CHART_PRIOR_CUMULATIVE_M17_M22, _FORMAL_CHART_PRIOR_M22_NATIVE_SAMPLE, _FORMAL_CHART_PRIOR_M22_LIFETIME, _FORMAL_CHART_PRIOR_WORKSPACE_CHOOSER, _FORMAL_CHART_PRIOR_RESULTS_WORKSPACE_GUIDES, _FORMAL_CHART_PRIOR_NAMED_MODEL_ENDPOINTS, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_STUDY, _FORMAL_CHART_PRIOR_FITTED_STUDY_ADOPTION, _FORMAL_CHART_PRIOR_FITTED_PAIR_INTERSECTIONS, _FORMAL_CHART_PRIOR_FITTED_PAIR_CHOOSER, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_INTEGRAL, _FORMAL_CHART_PRIOR_JOB_SETTINGS_READ, _FORMAL_CHART_PRIOR_RETAINED_FIT_SNAPSHOT, _FORMAL_CHART_PRIOR_PIECEWISE_ADDITION, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_SCALE, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_DIAGNOSTIC, _FORMAL_CHART_PRIOR_PIECEWISE_RESOURCE_STATUS, _FORMAL_CHART_PRIOR_ARTICLE_OPERAND_PROTECTED, _FORMAL_CHART_PRIOR_FUNCTION_COPY_CATALOG_BOUND, _FORMAL_CHART_PRIOR_RELEASE_SCRIPT, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PCHIP, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PAIR_EXTREMA, _FORMAL_CHART_PRIOR_EXTREMA_RUNTIME, _FORMAL_CHART_PRIOR_EXTREMA_LIFETIME_GRAPH, _FORMAL_CHART_PRIOR_EXTREMA_SINGLE_ADMISSION, _FORMAL_CHART_PRIOR_RAM_V2, _FORMAL_CHART_PRIOR_RESOURCE_JOB_LOCK, _FORMAL_CHART_PRIOR_QUANTITY_EXP_STALE, _FORMAL_CHART_PRIOR_RELEASE012_GUARD, _FORMAL_CHART_PRIOR_WORKSPACE_CURVE, _FORMAL_CHART_PRIOR_CURVE_CANCEL_GUIDE, _FORMAL_CHART_PRIOR_MANUALS_98E7, _FORMAL_CHART_PRIOR_GENERATOR_PLOT, _FORMAL_CHART_PRIOR_PLOT_API_INFO, _FORMAL_CHART_PRIOR_STORED_FIT_SHAPE, _FORMAL_CHART_PRIOR_EDITORIAL_95C8):
            previous = current
        if name == 'core/workspace/libgxtxt_workspace.so' and reference == _FORMAL_CHART_PRIOR_WORKSPACE_WRITE_RECOVERY6386:
            previous = (10463600, 'ab9ebc7478f9116bcf997efaa5222d5f83b090f66c044448e65f074521856e35')
        if name == 'core/workspace/libgxtxt_workspace.so' and reference == _FORMAL_CHART_PRIOR_EXPRESSION_SOURCE_CUSTODY:
            previous = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        if name == 'core/workspace/libgxtxt_workspace.so' and reference == _FORMAL_CHART_PRIOR_PREVIEW_SERIAL_F5DD:
            previous = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        if name == 'core/workspace/libgxtxt_workspace.so' and reference == _FORMAL_CHART_PRIOR_SCALAR_GUARDED_OPERATIONS:
            previous = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        if name == 'core/workspace/libgxtxt_workspace.so' and reference == _FORMAL_CHART_PRIOR_NATIVE3D_TRUSTED_OS_MEMORY:
            previous = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        if name == 'core/workspace/libgxtxt_workspace.so' and reference == _FORMAL_CHART_PRIOR_ALGEBRA_PUBLIC_FEEDBACK_PREVIEW:
            previous = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        if name == 'core/workspace/libgxtxt_workspace.so' and reference == _FORMAL_CHART_PRIOR_MATH_GRAPH_PICK_VIEWPORT:
            previous = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        if name == 'core/workspace/libgxtxt_workspace.so' and reference in (_FORMAL_CHART_PRIOR_MATH_GRAPH_PICK_VIEWPORT, _FORMAL_CHART_PRIOR_FINITE_TERM_SELECTION, _FORMAL_CHART_PRIOR_ALGEBRA_OPERAND_HISTORY, _FORMAL_CHART_PRIOR_CUMULATIVE_M17_M22, _FORMAL_CHART_PRIOR_M22_NATIVE_SAMPLE, _FORMAL_CHART_PRIOR_M22_LIFETIME, _FORMAL_CHART_PRIOR_WORKSPACE_CHOOSER, _FORMAL_CHART_PRIOR_RESULTS_WORKSPACE_GUIDES, _FORMAL_CHART_PRIOR_NAMED_MODEL_ENDPOINTS, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_STUDY, _FORMAL_CHART_PRIOR_FITTED_STUDY_ADOPTION, _FORMAL_CHART_PRIOR_FITTED_PAIR_INTERSECTIONS, _FORMAL_CHART_PRIOR_FITTED_PAIR_CHOOSER, _FORMAL_CHART_PRIOR_FITTED_POLYNOMIAL_INTEGRAL, _FORMAL_CHART_PRIOR_JOB_SETTINGS_READ, _FORMAL_CHART_PRIOR_RETAINED_FIT_SNAPSHOT, _FORMAL_CHART_PRIOR_PIECEWISE_ADDITION, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_SCALE, _FORMAL_CHART_PRIOR_PIECEWISE_PRODUCT_DIAGNOSTIC, _FORMAL_CHART_PRIOR_PIECEWISE_RESOURCE_STATUS, _FORMAL_CHART_PRIOR_ARTICLE_OPERAND_PROTECTED, _FORMAL_CHART_PRIOR_FUNCTION_COPY_CATALOG_BOUND, _FORMAL_CHART_PRIOR_RELEASE_SCRIPT, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PCHIP, _FORMAL_CHART_PRIOR_RETAINED_FITTER_PAIR_EXTREMA, _FORMAL_CHART_PRIOR_EXTREMA_RUNTIME, _FORMAL_CHART_PRIOR_EXTREMA_LIFETIME_GRAPH, _FORMAL_CHART_PRIOR_EXTREMA_SINGLE_ADMISSION, _FORMAL_CHART_PRIOR_RAM_V2, _FORMAL_CHART_PRIOR_RESOURCE_JOB_LOCK, _FORMAL_CHART_PRIOR_QUANTITY_EXP_STALE, _FORMAL_CHART_PRIOR_RELEASE012_GUARD, _FORMAL_CHART_PRIOR_WORKSPACE_CURVE, _FORMAL_CHART_PRIOR_CURVE_CANCEL_GUIDE, _FORMAL_CHART_PRIOR_MANUALS_98E7, _FORMAL_CHART_PRIOR_GENERATOR_PLOT, _FORMAL_CHART_PRIOR_PLOT_API_INFO, _FORMAL_CHART_PRIOR_STORED_FIT_SHAPE, _FORMAL_CHART_PRIOR_EDITORIAL_95C8):
            previous = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        archived = dict(path=name, size=previous[0], sha256=previous[1])
        if name == 'core/workspace/libgxtxt_workspace.so':
            if current != (10463600, 'ab9ebc7478f9116bcf997efaa5222d5f83b090f66c044448e65f074521856e35'):
                fail('The formal chart native library differs from its exact reviewed predecessor')
            current = (946792, 'b5d893159001c1abe5e81620a52a3e0a7118aedc489b4973f237057501e17c6f')
        installed = dict(path=name, size=current[0], sha256=current[1])
        if ([row for row in old_backend['framework_files'] if row['path'] == name] != [archived]
                or [row for row in current_backend['framework_files'] if row['path'] == name] != [installed]):
            fail('The original formal chart differs from its fixed qualified scientific inputs')
        read_framework(name, *current)



# MP019: a deployment-only transition for exact contracts actually shipped in
# P012 and the locally installed MP001 scalar profile. Scientific declarations
# remain immutable. The new active runtime is independently authenticated by
# the original Host and worker; no historical executable is admitted.
def _mp019_remap(value, mapping):
    if isinstance(value, dict):
        return {key: _mp019_remap(item, mapping) for key, item in value.items()}
    if isinstance(value, list):
        return [_mp019_remap(item, mapping) for item in value]
    if isinstance(value, str):
        return mapping.get(value, value)
    return value


def _mp019_deployment(catalog):
    deployment = catalog.get('mp019_deployment_transition')
    if deployment is None:
        return None
    if (type(deployment) is not dict or set(deployment) != {
            'schema', 'predecessors', 'backend_sha256', 'framework_transitions', 'actors'}
            or deployment['schema'] != 'gxtxt.p012.mp019.deployment.v1'):
        fail('Malformed MP019 deployment transition')
    return deployment


def _mp019_closure(old, current, old_sha, current_sha, deployment, read_framework):
    read_framework = _release_evidence_reader(read_framework)
    # The catalog binds both exact declarations; the active bytes are read
    # through the ordinary held owner, not inferred from a stored Dataset.
    if deployment['backend_sha256'].get(old_sha) != current_sha:
        fail('MP019 has no exact installed backend transition')
    from gxtxt_mathematical_worker_v1 import portable_backend
    projected = portable_backend(old)
    if (set(projected) != set(current) or any(projected[k] != current[k] for k in projected
            if k != 'framework_files')):
        fail('Portable deployment cannot change a scientific execution contract')
    old_rows = old['framework_files']
    new_rows = current['framework_files']
    prior = {row['path']: row for row in old_rows}
    active = {row['path']: row for row in new_rows}
    if (len(prior) != len(old_rows) or len(active) != len(new_rows)
            or prior.keys() != active.keys()):
        fail('MP019 requires the identical original framework inventory')
    transitions = deployment['framework_transitions']
    for path, row in prior.items():
        new = active[path]
        if row == new:
            continue
        change = transitions.get(path)
        if (type(change) is not dict or set(change) != {'before','after'}
                or row != dict(path=path, **change['before'])
                or new != dict(path=path, **change['after'])):
            fail('MP019 cannot qualify an unregistered framework change')
        raw = read_framework(path, new['size'], new['sha256'])
        if len(raw) != new['size'] or hashlib.sha256(raw).hexdigest() != new['sha256']:
            fail('MP019 installed source differs from its exact admitted successor')
    # The installer admits the local runtime and all file digests, independently
    # of historical data. Retain the same environment keys and original
    # executable/function selection. No old runtime permission is inherited.
    if (set(old['environment']) != set(current['environment'])
            or any(value is not None for value in current['environment'].values())):
        fail('MP019 requires its exact prepared local runtime environment')


def _mp019_actor_closure(old, current, original_catalog, read_framework):
    catalog = json.loads(read_framework('core/mathematics/runtime/catalog.json', 2097152, None))
    deployment = _mp019_deployment(catalog)
    if deployment is None:
        return False
    matches = []
    for row in deployment['actors']:
        if row['catalog_sha256'] != original_catalog:
            continue
        a, b = row['archived'], row['current']
        # The previous actor and its current successor are independently
        # exact package-owned files, never paths selected by stored data.
        archived = json.loads(read_framework(a['path'], 1048576, a['sha256']))
        active = json.loads(read_framework(b['path'], 1048576, b['sha256']))
        if archived == old and active == current:
            matches.append(row)
    if not matches:
        return False
    # Some original actors have identical bytes. Each matching registration
    # must independently authorize the same exact transition.
    for row in matches:
        _mp019_closure(old, current, row['archived']['sha256'],
                       row['current']['sha256'], deployment, read_framework)
    return True


def _mp019_select(captured, reference, catalog, current_manifest, current_profile,
                  current_backend, read_framework):
    deployment = _mp019_deployment(catalog)
    if deployment is None or reference not in deployment['predecessors']:
        return False
    provider = reference['provider_id']
    old_profile = captured['profile']
    old_manifest = captured['provider']
    old_backend = captured['backend']
    historical = captured['catalog']
    mapping = deployment['backend_sha256']
    _check_catalog(historical, catalog, read_framework)
    path = 'plugins/models/'+provider+'/backend.json'
    if (old_profile.get('backend_manifest') != dict(path=path,sha256=reference['backend_sha256'])
            or current_profile.get('backend_manifest',{}).get('path') != path
            or _mp019_remap(old_manifest, mapping) != current_manifest
            or _mp019_remap(old_profile, mapping) != current_profile):
        fail('MP019 predecessor differs from the original scientific declaration')
    current_sha = current_profile['backend_manifest']['sha256']
    raw = read_framework(path, 1048576, current_sha)
    if json.loads(raw) != current_backend:
        fail('MP019 active closure changed during historical read')
    _mp019_closure(old_backend, current_backend, reference['backend_sha256'],
                   current_sha, deployment, read_framework)
    # The previous profile must actually have been registered in its original
    # release catalog. The current selector cannot manufacture a new history.
    old_registered = [row for name, rows in historical.items()
                      if name.endswith('_profiles') and isinstance(rows,list)
                      for row in rows
                      if row.get('provider_id')==provider and row.get('path')==
                          'plugins/models/'+provider+'/profile.json']
    if old_registered != [dict(provider_id=provider,path='plugins/models/'+provider+'/profile.json',
                              sha256=reference['profile_sha256'])]:
        fail('MP019 predecessor lacks its original registered profile')
    # Qualify the exact retained Numeric actor, if the original declaration
    # bound one of the separately registered actors.
    old_deps = [dep['reference'] for dep in old_manifest['pinned_dependencies']]
    new_deps = [dep['reference'] for dep in current_manifest['pinned_dependencies']]
    for old_dep, new_dep in zip(old_deps,new_deps):
        if old_dep['id']=='NUMERIC_API_v1':
            rows = [row for row in deployment['actors']
                    if row['provider_id']==provider and row['manifest_sha256']==reference['manifest_sha256']
                    and row['archived']['sha256']==old_dep['content_sha256']
                    and row['current']['sha256']==new_dep['content_sha256']]
            if rows:
                if len(rows)!=1:fail('MP019 actor transition is ambiguous')
                row=rows[0];a,b=row['archived'],row['current']
                old_actor=json.loads(read_framework(a['path'],1048576,a['sha256']))
                new_actor=json.loads(read_framework(b['path'],1048576,b['sha256']))
                _mp019_closure(old_actor,new_actor,a['sha256'],b['sha256'],deployment,read_framework)
                captured['release_actor']=dict(archived=a,current=b,original_catalog=reference['catalog_sha256'])
        elif old_dep['id']=='polynomial.scaled_binary64_v1':
            captured['piecewise_derivative_runtime_transition']=dict(
                previous_sha256=old_dep['content_sha256'],current_sha256=new_dep['content_sha256'])
    captured['mp019_deployment_transition']=True
    return True


def _select_impl(catalog, provider, manifest_sha256, current_manifest, current_profile,
           current_backend, read_framework):
    """Resolve a registered digest through the caller's original held file owner.

    read_framework(relative, maximum, expected) must be the original current
    Host capture or managed worker's framework-file reader, never a Dataset
    callback. The caller checks the complete stored binding, state, scientific
    source, original Units and projections with the resulting exact data.
    """
    if (provider not in PROVIDERS | {_FORMAL_CHART_PROVIDER} or type(manifest_sha256) is not str
            or re.fullmatch('[a-f0-9]{64}', manifest_sha256) is None):
        fail('The stored Function has no supported exact historical contract identity')
    policy = catalog.get('function_read_contract_policy')
    references = catalog.get('function_read_contracts')
    if (type(policy) is not dict or set(policy) != {'schema', 'maximum_records'}
            or policy['schema'] != READ_CONTRACT_POLICY_SCHEMA
            or type(policy['maximum_records']) is not int or policy['maximum_records'] < 1
            or type(references) is not list or len(references) > policy['maximum_records']):
        fail('Installed historical read contracts exceed their fixed catalog profile')
    seen = set()
    for row in references:
        if (type(row) is not dict or set(row) != REFERENCE_FIELDS
                or row['provider_id'] not in PROVIDERS | {_FORMAL_CHART_PROVIDER}
                or row['compatibility'] != 'same-scientific-sources.v1'
                or any(type(row[key]) is not str or re.fullmatch('[a-f0-9]{64}', row[key]) is None
                       for key in REFERENCE_FIELDS-{'provider_id', 'compatibility'})):
            fail('Installed historical read contract registration is malformed')
        identity = (row['provider_id'], row['manifest_sha256'])
        if identity in seen:
            fail('Installed historical read contracts are ambiguous')
        seen.add(identity)
    matches = [row for row in references if row['provider_id'] == provider
               and row['manifest_sha256'] == manifest_sha256]
    if len(matches) != 1:
        fail('No authenticated installed read contract matches this stored Function')
    reference = deepcopy(matches[0])
    root = 'plugins/models/'+provider+'/read_contracts/'+manifest_sha256+'/'
    captured = {}
    for name, digest_key in (('provider', 'manifest_sha256'), ('profile', 'profile_sha256'),
                             ('backend', 'backend_sha256'), ('catalog', 'catalog_sha256')):
        limit = {'profile': 65536, 'catalog': 2097152}.get(name, 1048576)
        raw = read_framework(root+name+'.json', limit, reference[digest_key])
        if type(raw) is not bytes or hashlib.sha256(raw).hexdigest() != reference[digest_key]:
            fail('Historical read contract bytes differ from the installed registration')
        captured[name+'_bytes'] = raw
        captured[name] = json.loads(raw)
    if _mp019_select(captured, reference, catalog, current_manifest, current_profile,
                     current_backend, read_framework):
        captured['reference'] = reference
        captured['scope'] = 'historical_data_validation_only_current_runtime_separate'
        return captured
    if provider == _FORMAL_CHART_PROVIDER:
        _select_original_formal_chart(captured, reference, catalog, current_manifest, current_profile,
                                      current_backend, read_framework)
        captured['reference'] = reference
        captured['scope'] = 'historical_data_validation_only_current_runtime_separate'
        return captured
    historical_catalog = captured['catalog']
    _check_catalog(historical_catalog, catalog, read_framework)
    old_manifest, old_profile, old_backend = (captured[key] for key in ('provider', 'profile', 'backend'))
    if (old_manifest.get('provider_id') != provider or old_profile.get('provider_id') != provider
            or current_manifest.get('provider_id') != provider or current_profile.get('provider_id') != provider
            or old_backend.get('schema') != current_backend.get('schema')):
        fail('Historical contract does not identify this installed scientific provider')
    if any(manifest_sha256 == release.get(provider) for release in RELEASE_MANIFESTS.values()):
        _select_release(captured, provider, reference, catalog, current_manifest, current_profile,
                        current_backend, read_framework)
        captured['reference'] = reference
        captured['scope'] = 'historical_data_validation_only_current_runtime_separate'
        return captured
    if provider in (PIECEWISE_PROVIDER, PHYSICAL_PROVIDER, KOREN_PROVIDER, PULSE_PROVIDER, VARIATIONAL_PROVIDER):
        fail('This historical Function requires an exact qualified release registration')
    comparison_catalog = catalog
    historical_dense = False
    if provider == FINITE_PROVIDER and current_manifest['provider_version'] == '1.2.0':
        predecessor = _dense_predecessor(catalog,current_manifest,current_profile,current_backend,read_framework)
        historical_dense = manifest_sha256 in DENSE_ACTORS
        if not historical_dense:
            current_manifest,current_profile,comparison_catalog = (predecessor[k] for k in ('provider','profile','catalog'))
    old_backend_sha = reference['backend_sha256']
    new_backend_sha = current_profile['backend_manifest']['sha256']
    if (old_profile['backend_manifest'] != dict(path='plugins/models/'+provider+'/backend.json', sha256=old_backend_sha)
            or current_profile['backend_manifest']['path'] != 'plugins/models/'+provider+'/backend.json'):
        fail('Historical profile does not preserve its exact original backend reference')
    # Only the incidental original Host closure may differ. Scientific contracts,
    # capabilities, operation authority, budgets and serializer remain exact.
    compatible_manifest = deepcopy(old_manifest)
    dependencies = compatible_manifest.get('pinned_dependencies')
    finite_v2 = provider == FINITE_PROVIDER and current_manifest.get('provider_version') == '1.1.0'
    historical_v2 = finite_v2 and old_manifest.get('provider_version') == '1.1.0'
    if (type(dependencies) is not list or len(dependencies) != (2 if historical_v2 or historical_dense or provider == SERIES_PROVIDER else 1)
            or dependencies[0]['reference']['content_sha256'] != old_backend_sha):
        fail('Historical provider does not bind its exact archived backend')
    dependencies[0]['reference']['content_sha256'] = new_backend_sha
    compatible_profile = deepcopy(old_profile)
    compatible_profile['backend_manifest']['sha256'] = new_backend_sha
    if provider == 'polynomial.scaled_binary64_v1':
        if (compatible_profile['owner']['implementation_source']['content_sha256'] != old_backend_sha
                or len(compatible_profile['dependencies']) != 1
                or compatible_profile['dependencies'][0]['source']['content_sha256'] != old_backend_sha):
            fail('Historical retained profile does not preserve its original owner and dependencies')
        compatible_profile['owner']['implementation_source']['content_sha256'] = new_backend_sha
        compatible_profile['dependencies'][0]['source']['content_sha256'] = new_backend_sha
        _rebind_polynomial_numeric_authority(compatible_manifest, compatible_profile, old_backend,
                                             current_backend, read_framework)
    old_rows = old_backend.get('framework_files')
    new_rows = current_backend.get('framework_files')
    if type(old_rows) is not list or type(new_rows) is not list:
        fail('Scientific source inventories are unavailable')
    old_files = {row['path']: row for row in old_rows}
    new_files = {row['path']: row for row in new_rows}
    if len(old_files) != len(old_rows) or len(new_files) != len(new_rows):
        fail('Scientific source inventories contain duplicate paths')
    required = {'core/mathematics/'+name for name in SCIENTIFIC_FILES}
    if provider == SERIES_PROVIDER:
        required.update(('core/mathematics/functional_series_source_v1.py',
                         'core/mathematics/formal_series_prefix_program_v1.py'))
        current_sha = current_manifest['pinned_dependencies'][1]['reference']['content_sha256']
        archive = series_actor_reference(catalog,manifest_sha256,current_sha)
        if (archive is None or dependencies[1]['reference']['content_sha256'] != archive['sha256']
                or historical_catalog.get('series_execution_profiles') != [dict(provider_id=provider,
                    backend_manifest=dict(path=SERIES_BACKEND,sha256=archive['sha256']))]):
            fail('Historical series has no matching registered prefix actor')
        dependencies[1]['reference']['content_sha256'] = current_sha
    if provider == FINITE_PROVIDER:
        required.update((FINITE_DOMAIN_SOURCE, FINITE_RULE_SOURCE_V1,
                         'core/mathematics/finite_sum_source_qualifications_v1.py'))
    if historical_v2 or historical_dense:
        required.add(FINITE_RULE_SOURCE_V2)
    if historical_dense:
        required.update(('core/mathematics/finite_sum_source_v3.py',
                         'core/mathematics/finite_dense_domain_v1.py',
                         'core/mathematics/ast_indexed_notation_v1.py'))
        archived_actor, _ = DENSE_ACTORS[manifest_sha256]
        if (historical_catalog.get('finite_dense_execution_profiles') != [
                dict(provider_id=FINITE_PROVIDER, backend_manifest=dict(path=FINITE_DENSE_BACKEND, sha256=archived_actor))]
                or dependencies[1]['reference']['content_sha256'] != archived_actor):
            fail('The historical indexed source must bind its exact archived Numeric actor')
        dependencies[1]['reference']['content_sha256'] = current_manifest['pinned_dependencies'][1]['reference']['content_sha256']
    if finite_v2:
        actor, numeric_sha = _finite_actor(comparison_catalog, current_manifest)
        if historical_v2:
            _, historical_numeric_sha = _finite_actor(historical_catalog,old_manifest)
            operations = compatible_manifest['operations']
            if ([op['operation_id'] for op in operations] != ['construct_function', 'evaluate']
                    or operations[0]['semantic_validator_ids'] != [FINITE_RULE_V2]
                    or operations[0]['authority']['implementation_sha256']
                    != old_files.get(FINITE_RULE_SOURCE_V2, {}).get('sha256')
                    or compatible_profile['semantic_rule_id'] != FINITE_RULE_V2
                    or operations[1] != _finite_evaluation(operations[0], historical_numeric_sha)):
                fail('The historical finite evaluator differs from the original registered operation')
            # The saved declaration remains the read owner. Reconcile the two explicit
            # execution references only for comparing the current declaration.
            compatible_manifest['pinned_dependencies'][1] = current_manifest['pinned_dependencies'][1]
            operations[1]['authority']['implementation_sha256'] = numeric_sha
        else:
            _upgrade_finite_constructor(compatible_manifest, compatible_profile, current_manifest,
                                        old_files, new_files, numeric_sha, read_framework)
    if compatible_manifest != current_manifest:
        fail('Historical declaration differs from the current scientific contract')
    if compatible_profile != current_profile:
        fail('Historical profile changes scientific meaning or retained-state constraints')
    selected = {name for name in old_files if name.startswith('core/mathematics/')
                and not name.startswith('core/mathematics/runtime/')}
    if provider in (FINITE_PROVIDER, 'function.scalar_real_ast_v1'):
        # The numerical compiler is used only after a stored evaluation request.
        selected.discard('core/mathematics/finite_polynomial_program_v1.py')
    if not required <= selected:
        fail('Historical contract lacks the fixed complete scientific source owners')
    declaration = (provider, manifest_sha256, reference['profile_sha256'],
                   reference['backend_sha256'], reference['catalog_sha256'])
    unit_owner = 'core/mathematics/unit_type_semantics_v1.py'
    inspector = 'core/mathematics/function_logical_inspection_v1.py'
    scientific_changes = {**ALGEBRA_SCHEMA_REFERENCES_TRANSITIONS,
                          unit_owner: JOB05_VIEWER_UNIT_TRANSITIONS[unit_owner],
                          inspector: FOURIER_PROVIDER_TRANSITIONS[inspector]}
    # Admit only exact old sum preimages. Other archived source identities keep their original refusal.
    for path in ('core/mathematics/retained_polynomial_addition_v1.py', 'core/mathematics/retained_polynomial_publication_v1.py'):
        pair = HISTORICAL_POLYNOMIAL_ALGEBRA_UNITS_TRANSITIONS[path]
        if old_files.get(path) == dict(path=path, size=pair[0][0], sha256=pair[0][1]):
            scientific_changes[path] = pair
    if declaration in (JOB05_AST_DECLARATION, JOB05_RETAINED_DECLARATION):
        scientific_changes.update(JOB05_AST_VIEWER_CHANGES)
    for name in sorted(selected):
        row = old_files[name]
        current_row = new_files.get(name)
        if row != current_row:
            if name == SHARED_AST_INSPECTOR:
                oldest, predecessor = QUADRATIC_VIEWER_TRANSITIONS[name]
                before, after = MATH_WORKSPACE_DECLARATION_TRANSITIONS[name]
                if (before == predecessor
                        and row in [dict(path=name, size=old[0], sha256=old[1]) for old in (oldest, before)]
                        and current_row == dict(path=name, size=after[0], sha256=after[1])):
                    read_framework(name, *after)
                    continue
            # Only these two exact presentation postimages differ for the
            # previously admitted generic AST/interpreter source inventory.
            if name in (SHARED_AST_INSPECTOR, 'core/mathematics/ast_function_inspection_v1.script_bridge_policy.json'):
                before, after = QUADRATIC_VIEWER_TRANSITIONS[name]
                if (row == dict(path=name, size=before[0], sha256=before[1])
                        and current_row == dict(path=name, size=after[0], sha256=after[1])):
                    read_framework(name, *after)
                    continue
            if name not in scientific_changes:
                fail('Historical scientific validation or notation code differs from the current owner')
            before, after = scientific_changes[name]
            if name == unit_owner:
                intermediate, latest = SPATIAL_ROLES_SI_TRANSITIONS[unit_owner]
                if after != intermediate:
                    fail('The reviewed Unit owner transitions are discontinuous')
                if row == dict(path=name, size=intermediate[0], sha256=intermediate[1]):
                    before = intermediate
                after = latest
            if name == inspector:
                for transitions in (LAPLACE_PULSE_TRANSITIONS, HISTORICAL_INSPECTION_TRANSITIONS, FINITE_TERM_SELECTION_TRANSITIONS):
                    intermediate, latest = transitions[inspector]
                    if after != intermediate:
                        fail('The reviewed logical inspector transitions are discontinuous')
                    if row == dict(path=name, size=intermediate[0], sha256=intermediate[1]):
                        before = intermediate
                    after = latest
            if (row != dict(path=name, size=before[0], sha256=before[1])
                    or current_row != dict(path=name, size=after[0], sha256=after[1])):
                fail('A historical scientific source differs from its exact reviewed transition')
        read_framework(name, current_row['size'], current_row['sha256'])
    captured['reference'] = reference
    captured['scope'] = 'historical_data_validation_only_current_runtime_separate'
    return captured

# Historic contracts remain data, never importable executable providers.
# Reuse the already qualified release comparisons against exact archived
# P012 declarations, after independently verifying the active deployment.
def _portable_legacy_view(catalog, read_framework):
    deployment = _mp019_deployment(catalog)
    if deployment is None:
        fail('Missing portable deployment registry')
    refs = deployment['predecessors']
    counts = {}
    for ref in refs:
        key = ref['catalog_sha256']
        counts[key] = counts.get(key, 0) + 1
    common = [key for key, n in counts.items() if n == max(counts.values())]
    if len(common) != 1:
        fail('Ambiguous original release catalog')
    anchors = {r['provider_id']: r for r in refs if r['catalog_sha256'] == common[0]}
    if len(anchors) != counts[common[0]]:
        fail('Ambiguous original release provider')
    catalog_path = 'core/mathematics/runtime/catalog.json'

    def exact(path, maximum, digest):
        raw = read_framework(path, maximum, digest)
        if type(raw) is not bytes or len(raw)>maximum or hashlib.sha256(raw).hexdigest()!=digest:
            fail('Archived deployment data differs from its registered digest')
        return raw

    def root(ref):
        return 'plugins/models/'+ref['provider_id']+'/read_contracts/'+ref['manifest_sha256']+'/'

    first = next(iter(anchors.values()))
    catalog_bytes = exact(root(first)+'catalog.json', 2097152, common[0])
    original_catalog = json.loads(catalog_bytes)
    if original_catalog.get('mp019_deployment_transition') is not None:
        fail('Original release catalog must precede deployment')
    by_path = {}
    for provider, ref in anchors.items():
        for name, key, limit in (('provider','manifest_sha256',1048576),
                                 ('profile','profile_sha256',65536),
                                 ('backend','backend_sha256',1048576)):
            rel='plugins/models/'+provider+'/'+name+'.json'
            by_path[rel]=(root(ref)+name+'.json',ref[key],limit,name)
    for row in deployment['actors']:
        if row['catalog_sha256']==common[0]:
            rel=row['current']['path']
            record=(row['archived']['path'],row['archived']['sha256'],1048576,'backend')
            if rel in by_path and by_path[rel]!=record:
                fail('Ambiguous original execution actor')
            by_path[rel]=record
    verified = {}
    projected = {}
    def old_file(path, maximum, expected):
        archive,digest,limit,kind=by_path[path]
        if expected is not None and digest!=expected:
            fail('Unregistered original declaration identity')
        if path not in projected:
            raw=exact(archive,limit,digest)
            active=read_framework(path,limit,None)
            actual=hashlib.sha256(active).hexdigest()
            if kind=='backend':
                _mp019_closure(json.loads(raw),json.loads(active),digest,actual,deployment,read_framework)
            elif _mp019_remap(json.loads(raw),deployment['backend_sha256'])!=json.loads(active):
                fail('Active declaration differs from qualified original')
            projected[path]=raw
        raw=projected[path]
        if len(raw)>maximum:
            fail('Original declaration exceeds reader bound')
        return raw

    def proof_reader(path, maximum, expected=None):
        # The old bytes are returned only to this validation call. All actual
        # framework files continue to be checked by the active reader.
        if path==catalog_path and (expected is None or expected==common[0]):
            if json.loads(read_framework(path,2097152,None))!=catalog:
                fail('Active catalog changed during historical proof')
            if len(catalog_bytes)>maximum:
                fail('Original catalog exceeds reader bound')
            return catalog_bytes
        if path in by_path and (expected is None or expected==by_path[path][1]):
            return old_file(path,maximum,expected)
        change=deployment['framework_transitions'].get(path)
        if change is not None and expected==change['before']['sha256']:
            before,after=change['before'],change['after']
            if before['size']>maximum:
                fail('Original source exceeds reader bound')
            if path not in verified:
                active=exact(path,after['size'],after['sha256'])
                if len(active)!=after['size']:
                    fail('Active source size changed')
                raw=exact('core/mathematics/runtime/deployment_preimages/'+before['sha256']+'.source',
                          before['size'],before['sha256'])
                if len(raw)!=before['size']:
                    fail('Original source size changed')
                verified[path]=raw
            return verified[path]
        return read_framework(path,maximum,expected)
    return original_catalog,anchors,by_path,proof_reader


def _read_optional_compatibility(framework, path, maximum, expected, inventory):
    """Resolve only a registered historical artifact, using its original digest."""
    from pathlib import Path
    from gxtxt_mathematical_worker_v1 import Refusal, read_regular

    if inventory.get('schema') != 'gxtxt.mathematics.compatibility-files.v1':
        fail('Invalid Mathematics compatibility file inventory')
    if (inventory.get('paths', {}).get(path) != expected
            or re.fullmatch(r'[a-f0-9]{64}', expected) is None):
        raise FileNotFoundError(path)
    roots = (
        framework / 'core/mathematics/runtime/compatibility-objects-v1',
        Path('/usr/share/gxtxt/mathematics/compatibility-objects-v1'),
    )
    for root in roots:
        candidate = root / 'objects' / expected
        if any(part.is_symlink() for part in (candidate, *candidate.parents)):
            fail('Mathematics compatibility files cannot use symbolic links')
        try:
            return read_regular(candidate, maximum, expected)
        except FileNotFoundError:
            continue
        except Refusal as error:
            fail(f'Mathematics compatibility object {expected} failed verification. {error}')
    raise ReadContractError(
        'ReadContractUnavailable',
        f'Missing historical Mathematics contract {path.split("/")[4]}. '
        'Install gxtxt-mathematics-compat and reopen the Dataset.',
    )


def _release_evidence_reader(read_framework):
    """Read immutable release evidence only for historical comparisons.

    The expected digest is supplied by the registered historical contract.
    This reader is never a runtime code loader or a replacement for the
    current Host/worker observations. Current catalog, provider metadata,
    and scientific payloads continue to use their normal readers.
    """
    if getattr(read_framework, '_gxtxt_release_evidence', False):
        return read_framework
    from pathlib import Path
    from zipfile import ZipFile
    framework = Path(__file__).resolve().parents[2]
    archive = framework / 'core/mathematics/runtime/mp020-source-evidence.zip'
    members = None
    inventory = None

    def evidence(path, maximum, expected=None):
        nonlocal members, inventory
        if expected is not None and type(path) is str and type(expected) is str:
            if re.fullmatch(r'plugins/models/[A-Za-z0-9_.-]+/read_contracts/[a-f0-9]{64}/[A-Za-z0-9_.-]+', path):
                try:
                    return read_framework(path, maximum, expected)
                except FileNotFoundError:
                    if inventory is None:
                        try:
                            raw = read_framework(
                                'core/mathematics/runtime/compatibility-files-v1.json', 4194304, None)
                        except FileNotFoundError:
                            # The additive reader also supports pre-split installations.
                            raise FileNotFoundError(path) from None
                        inventory = json.loads(raw)
                    return _read_optional_compatibility(framework, path, maximum, expected, inventory)
            if members is None:
                with ZipFile(archive) as handle:
                    members = set(handle.namelist())
            key = expected + '/' + path
            if key in members:
                with ZipFile(archive) as handle:
                    info = handle.getinfo(key)
                    if info.file_size > maximum:
                        fail('Archived release source exceeds the historical bound')
                    raw = handle.read(info)
                if len(raw) > maximum or hashlib.sha256(raw).hexdigest() != expected:
                    fail('Archived release evidence differs from its historical digest')
                return raw
        return read_framework(path, maximum, expected)

    evidence._gxtxt_release_evidence = True
    return evidence


def select(catalog, provider, manifest_sha256, current_manifest, current_profile,
           current_backend, read_framework):
    read_framework = _release_evidence_reader(read_framework)
    deployment=_mp019_deployment(catalog)
    if (deployment is None or current_backend.get('runtime_policy')!='configured-external-runtime.v1'
            or any(r['provider_id']==provider and r['manifest_sha256']==manifest_sha256
                   for r in deployment['predecessors'])):
        return _select_impl(catalog,provider,manifest_sha256,current_manifest,current_profile,
                            current_backend,read_framework)
    original,anchors,paths,proof_reader=_portable_legacy_view(catalog,read_framework)
    anchor=anchors.get(provider)
    if anchor is None:
        fail('Provider has no qualified original release')
    # Establish the current portable provider first; no historic file can
    # substitute for this independent active admission.
    _select_impl(catalog,provider,anchor['manifest_sha256'],current_manifest,current_profile,
                 current_backend,read_framework)
    base='plugins/models/'+provider+'/'
    prior_manifest=json.loads(proof_reader(base+'provider.json',1048576,anchor['manifest_sha256']))
    prior_profile=json.loads(proof_reader(base+'profile.json',65536,anchor['profile_sha256']))
    prior_backend=json.loads(proof_reader(base+'backend.json',1048576,anchor['backend_sha256']))
    result=_select_impl(original,provider,manifest_sha256,prior_manifest,prior_profile,
                        prior_backend,proof_reader)
    result['portable_legacy_qualified']=True
    # Convert only the successfully qualified active execution reference to
    # its actual registered portable successor. Original receipts stay intact.
    if 'release_actor' in result:
        actor=result['release_actor']['current']
        path=actor['path']
        rows=[r for r in deployment['actors'] if r['current']['path']==path and
              r['archived']['sha256']==actor['sha256']]
        if len(rows)!=1:
            fail('Historical execution actor has no unique portable successor')
        row=rows[0]
        proof_reader(path,1048576,actor['sha256'])
        result['release_actor']['current']=deepcopy(row['current'])
    if 'piecewise_derivative_runtime_transition' in result:
        tr=result['piecewise_derivative_runtime_transition']
        mapped=deployment['backend_sha256'].get(tr['current_sha256'])
        if mapped is None:
            fail('Historical derivative actor has no portable successor')
        tr['current_sha256']=mapped
    return result
