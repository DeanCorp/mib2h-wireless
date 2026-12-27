/* SPDX-License-Identifier: GPL-3.0-or-later. Test stand-in: the list on the screen is not there on a computer. */
package de.vw.mib.asl.internal.smartphoneintegration.model;

public class DeviceList {
    public void clear() { }
    public void setActiveElement(int i) { }
    public int getIndex(int id) { return 0; }
    public void updateDeviceList() { }
    public de.vw.mib.asl.internal.smartphoneintegration.transformer.SmartPhoneIntegrationDeviceListCollector getDeviceCollector(int i) { return null; }
    public de.vw.mib.asl.internal.smartphoneintegration.transformer.SmartPhoneIntegrationDeviceListCollector getActivatedElement() { return null; }
}
