import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';

import 'report_pptx_pack_types.dart';

const int _slideWidth = 12192000;
const int _slideHeight = 6858000;
const int _slideMarginX = 457200;
const int _contentWidth = _slideWidth - (_slideMarginX * 2);
const int _fileteHeight = 76200;
const int _kickerY = 121920;
const int _kickerHeight = 320040;
const int _titleY = 457200;
const int _titleHeight = 502920;
const int _bodyY = 1005840;
const int _footerLogo = 320040;
const int _footerBottom = 152400;
const int _footerY = _slideHeight - _footerBottom - _footerLogo;
const int _contentBottom = _footerY - _footerBottom;
const int _bodyHeight = _contentBottom - _bodyY;
const int _pictureAreaY = _bodyY;
const int _pictureAreaHeight = _bodyHeight;

/// Nitidez mínima tolerada ao ampliar a foto no slide: 72 DPI (914400
/// EMU/pol ÷ 72), não os 96 DPI antigos — permite a foto crescer mais e
/// preencher melhor o slide antes de travar a ampliação (a fonte já sobe
/// para `_slidePhotoMaxDimension` em `report_pptx_builder.dart`).
const int _emuPerPixel = 12700;
const int _tabPos = 3657600;
const int _titleSz = 2800;
const int _bodySz = 1800;
const int _kickerSz = 1400;
const int _footerSz = 1200;
const int _spcAft = 800;
const String _grpSpPr =
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/>'
    '<a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';
const String _nvGrp =
    '<p:nvGrpSpPr><p:cNvPr id="1" name="Grupo 1"/><p:cNvGrpSpPr/><p:nvPr/>'
    '</p:nvGrpSpPr>$_grpSpPr';

/// Fallback OOXML (#747) quando o shell Humanizado não está disponível.
class ReportPptxProgrammaticPacker {
  const ReportPptxProgrammaticPacker({required this.xmlEscape});
  final String Function(String) xmlEscape;

  static const _slideMime =
      'application/vnd.openxmlformats-officedocument.presentationml.slide+xml';
  static const _relsMime =
      'application/vnd.openxmlformats-package.relationships+xml';

  Uint8List pack(List<ReportPptxPackSlide> slides, ReportPptxPackImage logo) {
    final archive = Archive();
    final media = <int, List<PackMediaEntry>>{};
    var mediaIndex = 1;
    for (var i = 0; i < slides.length; i++) {
      final ext = slides[i].imageExt ?? 'jpeg';
      final entries = <PackMediaEntry>[];
      for (final image in [slides[i].image, slides[i].image2]) {
        if (image == null) continue;
        entries.add(
          PackMediaEntry(name: 'image$mediaIndex.$ext', bytes: image.bytes),
        );
        mediaIndex++;
      }
      if (entries.isNotEmpty) media[i + 1] = entries;
    }
    final logoName = 'image$mediaIndex.png';
    void addUtf8(String name, String xml) {
      archive.addFile(ArchiveFile.bytes(name, utf8.encode(xml)));
    }

    addUtf8('[Content_Types].xml', _contentTypesXml(slides.length));
    addUtf8('_rels/.rels', _packageRelsXml());
    addUtf8('docProps/core.xml', _corePropsXml());
    addUtf8('docProps/app.xml', _appPropsXml(slides.length));
    addUtf8('ppt/presentation.xml', _presentationXml(slides.length));
    addUtf8(
      'ppt/_rels/presentation.xml.rels',
      _presentationRelsXml(slides.length),
    );
    addUtf8('ppt/presProps.xml', _presPropsXml());
    addUtf8('ppt/viewProps.xml', _viewPropsXml());
    addUtf8('ppt/tableStyles.xml', _tableStylesXml());
    addUtf8('ppt/slideMasters/slideMaster1.xml', _slideMasterXml(logo));
    addUtf8(
      'ppt/slideMasters/_rels/slideMaster1.xml.rels',
      _slideMasterRelsXml(logoName),
    );
    addUtf8('ppt/slideLayouts/slideLayout1.xml', _slideLayoutXml());
    addUtf8(
      'ppt/slideLayouts/_rels/slideLayout1.xml.rels',
      _slideLayoutRelsXml(),
    );
    addUtf8('ppt/theme/theme1.xml', _themeXml());
    for (var i = 0; i < slides.length; i++) {
      final slideNum = i + 1;
      final slide = slides[i];
      final relMedia = media[slideNum] ?? const <PackMediaEntry>[];
      addUtf8(
        'ppt/slides/slide$slideNum.xml',
        _slideXml(slide, relMedia.isNotEmpty),
      );
      addUtf8(
        'ppt/slides/_rels/slide$slideNum.xml.rels',
        _slideRelsXml([for (final entry in relMedia) entry.name]),
      );
    }
    for (final entries in media.values) {
      for (final entry in entries) {
        archive.addFile(
          ArchiveFile.bytes('ppt/media/${entry.name}', entry.bytes),
        );
      }
    }
    archive.addFile(ArchiveFile.bytes('ppt/media/$logoName', logo.bytes));
    final zip = ZipEncoder().encode(archive);
    return Uint8List.fromList(zip);
  }

  String _contentTypesXml(int slideCount) {
    final lines = <String>[
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>',
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
      '<Default Extension="rels" ContentType="$_relsMime"/>',
      '<Default Extension="xml" ContentType="application/xml"/>',
      '<Default Extension="jpeg" ContentType="image/jpeg"/>',
      '<Default Extension="png" ContentType="image/png"/>',
      '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>',
      '<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>',
      '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>',
      '<Override PartName="/ppt/presProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"/>',
      '<Override PartName="/ppt/viewProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.viewProps+xml"/>',
      '<Override PartName="/ppt/tableStyles.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.tableStyles+xml"/>',
      '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>',
      '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>',
      '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>',
      for (var i = 1; i <= slideCount; i++)
        '<Override PartName="/ppt/slides/slide$i.xml" ContentType="$_slideMime"/>',
      '</Types>',
    ];
    return lines.join('\n');
  }

  String _packageRelsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>''';
  }

  String _corePropsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
<dc:title>SoloForte</dc:title>
<dc:creator>SoloForte</dc:creator>
</cp:coreProperties>''';
  }

  String _appPropsXml(int slideCount) {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
<Application>SoloForte</Application>
<Slides>$slideCount</Slides>
</Properties>''';
  }

  String _presentationXml(int slideCount) {
    final sldIds = StringBuffer();
    for (var i = 0; i < slideCount; i++) {
      sldIds.writeln('<p:sldId id="${256 + i}" r:id="rId${i + 2}"/>');
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
<p:sldIdLst>
$sldIds
</p:sldIdLst>
<p:sldSz cx="$_slideWidth" cy="$_slideHeight" type="screen16x9"/>
<p:notesSz cx="6858000" cy="9144000"/>
</p:presentation>''';
  }

  String _presentationRelsXml(int slideCount) {
    final rels = StringBuffer()
      ..writeln(
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>',
      );
    for (var i = 0; i < slideCount; i++) {
      rels.writeln(
        '<Relationship Id="rId${i + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide${i + 1}.xml"/>',
      );
    }
    const extras = ['presProps', 'viewProps', 'tableStyles'];
    final base = slideCount + 2;
    for (var i = 0; i < extras.length; i++) {
      final name = extras[i];
      rels.writeln(
        '<Relationship Id="rId${base + i}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/$name" Target="$name.xml"/>',
      );
    }
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
        '$rels</Relationships>';
  }

  String _slideMasterRelsXml(String logoName) {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/$logoName"/>
</Relationships>''';
  }

  String _slideMasterXml(ReportPptxPackImage logo) {
    final box = _fit(
      width: logo.width,
      height: logo.height,
      maxW: _footerLogo,
      maxH: _footerLogo,
      capDpi: false,
    );
    final logoY = _footerY + (_footerLogo - box.cy) ~/ 2;
    final brandX = _slideWidth - _slideMarginX - 2743200;
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree>
$_nvGrp
<p:sp><p:nvSpPr><p:cNvPr id="2" name="Filete"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$_slideWidth" cy="$_fileteHeight"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val="1428A0"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="pt-BR"/></a:p></p:txBody></p:sp>
<p:pic><p:nvPicPr><p:cNvPr id="3" name="Logo"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed="rId3"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr><a:xfrm><a:off x="$_slideMarginX" y="$logoY"/><a:ext cx="${box.cx}" cy="${box.cy}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:ln><a:noFill/></a:ln></p:spPr></p:pic>
<p:sp><p:nvSpPr><p:cNvPr id="4" name="Marca"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="$brandX" y="$_footerY"/><a:ext cx="2743200" cy="$_footerLogo"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></p:spPr><p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" rtlCol="0" anchor="ctr"/><a:lstStyle/><a:p><a:pPr algn="r"/>${_run('SoloForte', size: _footerSz, bold: false, color: '6E6E73')}</a:p></p:txBody></p:sp>
</p:spTree></p:cSld>
<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
<p:txStyles>
<p:titleStyle><a:lvl1pPr algn="ctr" rtl="0" eaLnBrk="1" latinLnBrk="0" hangingPunct="1"><a:defRPr sz="4400" kern="1200"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mj-lt"/><a:ea typeface="+mj-ea"/><a:cs typeface="+mj-cs"/></a:defRPr></a:lvl1pPr></p:titleStyle>
<p:bodyStyle><a:lvl1pPr marL="342900" marR="0" lvl="0" algn="l" defTabSz="914400" rtl="0" eaLnBrk="1" latinLnBrk="0" hangingPunct="1"><a:defRPr sz="3200" kern="1200"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:defRPr></a:lvl1pPr></p:bodyStyle>
<p:otherStyle><a:defPPr lvl="0" algn="l"/><a:lvl1pPr marL="342900" marR="0" lvl="0" algn="l" defTabSz="914400" rtl="0" eaLnBrk="1" latinLnBrk="0" hangingPunct="1"><a:defRPr sz="1800" kern="1200"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/></a:defRPr></a:lvl1pPr></p:otherStyle>
</p:txStyles>
</p:sldMaster>''';
  }

  String _presPropsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentationPr xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:showPr loop="0" showNarration="0" showAnimation="1" useTimings="1"/>
</p:presentationPr>''';
  }

  String _viewPropsXml() {
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<p:viewPr xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">\n'
        '<p:normalViewPr><p:restoredLeft sz="15620"/><p:restoredTop sz="94660"/></p:normalViewPr>\n'
        '<p:slideViewPr><p:cSldViewPr>'
        '<p:cViewPr><p:scale><a:sx n="100" d="100"/><a:sy n="100" d="100"/></p:scale><p:origin x="0" y="0"/></p:cViewPr>'
        '<p:guideLst/></p:cSldViewPr></p:slideViewPr>\n'
        '<p:notesTextViewPr/><p:gridSpacing cx="78028800" cy="78028800"/></p:viewPr>';
  }

  String _tableStylesXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:tblStyleLst xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" def="{5C22544A-7BC6-43B2-948B-7B34887676DD}"/>''';
  }

  String _slideLayoutRelsXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
</Relationships>''';
  }

  String _slideLayoutXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="title" preserve="1">
<p:cSld name="Title"><p:spTree>$_nvGrp</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sldLayout>''';
  }

  String _themeXml() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="SoloForte">
<a:themeElements>
<a:clrScheme name="SoloForte"><a:dk1><a:sysClr val="windowText" lastClr="000000"/></a:dk1><a:lt1><a:sysClr val="window" lastClr="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="2C5564"/></a:dk2><a:lt2><a:srgbClr val="F5F5F7"/></a:lt2><a:accent1><a:srgbClr val="1428A0"/></a:accent1><a:accent2><a:srgbClr val="2C5564"/></a:accent2><a:accent3><a:srgbClr val="059669"/></a:accent3><a:accent4><a:srgbClr val="E8A317"/></a:accent4><a:accent5><a:srgbClr val="D93025"/></a:accent5><a:accent6><a:srgbClr val="6E6E73"/></a:accent6><a:hlink><a:srgbClr val="1428A0"/></a:hlink><a:folHlink><a:srgbClr val="2C5564"/></a:folHlink></a:clrScheme>
<a:fontScheme name="SoloForte"><a:majorFont><a:latin typeface="Calibri Light"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont><a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>
<a:fmtScheme name="SoloForte"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:gradFill rotWithShape="1"><a:gsLst><a:gs pos="0"><a:schemeClr val="phClr"><a:tint val="50000"/></a:schemeClr></a:gs><a:gs pos="100000"><a:schemeClr val="phClr"><a:shade val="10000"/></a:schemeClr></a:gs></a:gsLst><a:lin ang="5400000" scaled="0"/></a:gradFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst><a:outerShdw blurRad="40000" dist="20000" dir="5400000" rotWithShape="0"><a:srgbClr val="000000"><a:alpha val="38000"/></a:srgbClr></a:outerShdw></a:effectLst></a:effectStyle><a:effectStyle><a:effectLst><a:outerShdw blurRad="40000" dist="23000" dir="5400000" rotWithShape="0"><a:srgbClr val="000000"><a:alpha val="35000"/></a:srgbClr></a:outerShdw></a:effectLst></a:effectStyle><a:effectStyle><a:effectLst><a:outerShdw blurRad="40000" dist="23000" dir="5400000" rotWithShape="0"><a:srgbClr val="000000"><a:alpha val="35000"/></a:srgbClr></a:outerShdw></a:effectLst><a:scene3d><a:camera prst="orthographicFront"/><a:lightRig rig="threePt" dir="t"><a:rot lat="0" lon="0" rev="1200000"/></a:lightRig></a:scene3d><a:sp3d extrusionH="25400" contourW="12700" prstMaterial="plastic"/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:gradFill rotWithShape="1"><a:gsLst><a:gs pos="0"><a:schemeClr val="phClr"><a:tint val="40000"/></a:schemeClr></a:gs><a:gs pos="50000"><a:schemeClr val="phClr"><a:shade val="99000"/></a:schemeClr></a:gs><a:gs pos="100000"><a:schemeClr val="phClr"><a:shade val="20000"/></a:schemeClr></a:gs></a:gsLst><a:path path="circle"><a:fillToRect l="50000" t="-80000" r="50000" b="180000"/></a:path></a:gradFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme>
</a:themeElements>
</a:theme>''';
  }

  String _slideRelsXml(List<String> mediaNames) {
    final rels = StringBuffer()
      ..writeln(
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>',
      );
    for (var i = 0; i < mediaNames.length; i++) {
      rels.writeln(
        '<Relationship Id="rId${i + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/${mediaNames[i]}"/>',
      );
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
$rels
</Relationships>''';
  }

  String _slideXml(ReportPptxPackSlide slide, bool hasImage) {
    final kicker = slide.kicker.isEmpty
        ? ''
        : _textShape(
            id: 5,
            name: 'Tipo',
            x: _slideMarginX,
            y: _kickerY,
            cx: _contentWidth,
            cy: _kickerHeight,
            paragraphs: [ReportPptxPackParagraph.plain(slide.kicker)],
            bold: false,
            size: _kickerSz,
            color: '6E6E73',
          );
    final titleShape = _textShape(
      id: 2,
      name: 'Text 2',
      x: _slideMarginX,
      y: _titleY,
      cx: _contentWidth,
      cy: _titleHeight,
      paragraphs: [ReportPptxPackParagraph.plain(slide.title)],
      bold: true,
      size: _titleSz,
      color: '2C5564',
    );
    final bodyShape = slide.paragraphs.isEmpty
        ? ''
        : _textShape(
            id: 3,
            name: 'Text 3',
            x: _slideMarginX,
            y: _bodyY,
            cx: _contentWidth,
            cy: _bodyHeight,
            paragraphs: slide.paragraphs,
            bold: false,
            size: _bodySz,
            color: '1D1D1F',
          );
    final slots = slide.image2 == null ? 1 : 2;
    final imageShape = hasImage && slide.image != null
        ? _pictureShape(
            id: 4,
            rId: 'rId2',
            image: slide.image!,
            slot: 0,
            slots: slots,
          )
        : '';
    final imageShape2 = slide.image2 == null
        ? ''
        : _pictureShape(
            id: 6,
            rId: 'rId3',
            image: slide.image2!,
            slot: 1,
            slots: 2,
          );
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
        '<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">\n'
        '<p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree>\n$_nvGrp\n$kicker\n$titleShape\n$bodyShape\n$imageShape\n$imageShape2\n'
        '</p:spTree></p:cSld>\n<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>\n</p:sld>';
  }

  String _textShape({
    required int id,
    required String name,
    required int x,
    required int y,
    required int cx,
    required int cy,
    required List<ReportPptxPackParagraph> paragraphs,
    required bool bold,
    required int size,
    required String color,
  }) {
    final runs = paragraphs
        .map((p) => _paragraphXml(p, bold: bold, size: size, color: color))
        .join('\n');
    return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></p:spPr>'
        '<p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0" rtlCol="0" anchor="t"/><a:lstStyle/>\n$runs\n</p:txBody></p:sp>';
  }

  String _paragraphXml(
    ReportPptxPackParagraph paragraph, {
    required bool bold,
    required int size,
    required String color,
  }) {
    final spacing = '<a:pPr><a:spcAft><a:spcPts val="$_spcAft"/></a:spcAft>';
    if (paragraph.isRow) {
      return '<a:p>$spacing<a:tabLst><a:tab pos="$_tabPos" algn="l"/></a:tabLst></a:pPr>'
          '${_run(xmlEscape(paragraph.label), size: size, bold: true, color: '2C5564')}'
          '${_run('&#9;', size: size, bold: false, color: '1D1D1F')}'
          '${_run(xmlEscape(paragraph.value), size: size, bold: false, color: '1D1D1F')}</a:p>';
    }
    return '<a:p>$spacing</a:pPr>${_run(xmlEscape(paragraph.text), size: size, bold: bold, color: color)}</a:p>';
  }

  String _run(
    String xmlText, {
    required int size,
    required bool bold,
    required String color,
  }) {
    return '<a:r><a:rPr lang="pt-BR" sz="$size" b="${bold ? 1 : 0}">'
        '<a:solidFill><a:srgbClr val="$color"/></a:solidFill>'
        '<a:latin typeface="+mn-lt"/><a:ea typeface="+mn-ea"/><a:cs typeface="+mn-cs"/>'
        '</a:rPr><a:t xml:space="preserve">$xmlText</a:t></a:r>';
  }

  /// Ajusta a imagem à área útil (sem distorcer, sem ampliar além de 96 dpi).
  String _pictureShape({
    required int id,
    required String rId,
    required ReportPptxPackImage image,
    int slot = 0,
    int slots = 1,
  }) {
    const gap = 182880;
    final maxW = slots == 1 ? _contentWidth : (_contentWidth - gap) ~/ slots;
    final box = _fit(
      width: image.width,
      height: image.height,
      maxW: maxW,
      maxH: _pictureAreaHeight,
      capDpi: true,
    );
    final origin = _slideMarginX + slot * (maxW + gap);
    final x = origin + (maxW - box.cx) ~/ 2;
    final y = _pictureAreaY + (_pictureAreaHeight - box.cy) ~/ 2;
    return '<p:pic><p:nvPicPr><p:cNvPr id="$id" name="Picture $id"/>'
        '<p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
        '<p:blipFill><a:blip r:embed="$rId"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
        '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="${box.cx}" cy="${box.cy}"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:ln><a:noFill/></a:ln></p:spPr></p:pic>';
  }

  PackEmuBox _fit({
    required int width,
    required int height,
    required int maxW,
    required int maxH,
    required bool capDpi,
  }) {
    if (width <= 0 || height <= 0) {
      final side = _footerLogo;
      return PackEmuBox(side > maxW ? maxW : side, side > maxH ? maxH : side);
    }
    var fit = maxW / width;
    final byHeight = maxH / height;
    if (byHeight < fit) fit = byHeight;
    if (capDpi && _emuPerPixel < fit) fit = _emuPerPixel.toDouble();
    return PackEmuBox(
      (width * fit).round().clamp(1, maxW),
      (height * fit).round().clamp(1, maxH),
    );
  }
}
